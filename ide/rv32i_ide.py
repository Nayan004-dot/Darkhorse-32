#!/usr/bin/env python3
"""
RV32I IDE & Serial Monitor for Sipeed Tang Nano 1K
Ubuntu 24.04 | Dependencies: python3-tk, python3-serial
"""

import re
import struct
import threading
import time
import tkinter as tk
from tkinter import filedialog, messagebox, scrolledtext, ttk

import serial
import serial.tools.list_ports

# ---------------------------------------------------------------------------
# RV32I 2-Pass Assembler
# ---------------------------------------------------------------------------

REGS = {
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7,
    "s0": 8, "fp": 8, "s1": 9,
    "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14, "a5": 15, "a6": 16, "a7": 17,
    "s2": 18, "s3": 19, "s4": 20, "s5": 21, "s6": 22, "s7": 23, "s8": 24, "s9": 25,
    "s10": 26, "s11": 27,
    "t3": 28, "t4": 29, "t5": 30, "t6": 31,
}
for i in range(32):
    REGS[f"x{i}"] = i


def parse_reg(tok: str) -> int:
    tok = tok.strip().lower()
    if tok not in REGS:
        raise ValueError(f"Unknown register: '{tok}'")
    return REGS[tok]


def parse_imm(tok: str) -> int:
    tok = tok.strip()
    if tok.startswith("'") and tok.endswith("'") and len(tok) == 3:
        return ord(tok[1])
    if tok.startswith("'\\") and tok.endswith("'") and len(tok) == 4:
        esc = {"n": 10, "r": 13, "t": 9, "0": 0, "\\": 92, "'": 39}
        return esc[tok[2]]
    return int(tok, 0)


def check_signed(val: int, bits: int, name: str) -> int:
    lo = -(1 << (bits - 1))
    hi = (1 << (bits - 1)) - 1
    if not (lo <= val <= hi):
        raise ValueError(f"Immediate {val} out of range for {bits}-bit signed ({name})")
    return val & ((1 << bits) - 1)


def enc_r(opcode, rd, funct3, rs1, rs2, funct7):
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode


def enc_i(opcode, rd, funct3, rs1, imm):
    imm12 = check_signed(imm, 12, "I-imm")
    return (imm12 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode


def enc_s(opcode, funct3, rs1, rs2, imm):
    imm12 = check_signed(imm, 12, "S-imm")
    return (((imm12 >> 5) & 0x7F) << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | ((imm12 & 0x1F) << 7) | opcode


def enc_b(opcode, funct3, rs1, rs2, offset):
    if offset % 2 != 0:
        raise ValueError(f"Branch offset {offset} not 2-byte aligned")
    imm13 = check_signed(offset, 13, "B-imm")
    b12 = (imm13 >> 12) & 1
    b11 = (imm13 >> 11) & 1
    b10_5 = (imm13 >> 5) & 0x3F
    b4_1 = (imm13 >> 1) & 0xF
    return (b12 << 31) | (b10_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (b4_1 << 8) | (b11 << 7) | opcode


def enc_u(opcode, rd, imm20):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | opcode


def enc_j(opcode, rd, offset):
    if offset % 2 != 0:
        raise ValueError(f"JAL offset {offset} not 2-byte aligned")
    imm21 = check_signed(offset, 21, "J-imm")
    b20 = (imm21 >> 20) & 1
    b19_12 = (imm21 >> 12) & 0xFF
    b11 = (imm21 >> 11) & 1
    b10_1 = (imm21 >> 1) & 0x3FF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | (rd << 7) | opcode


def parse_mem_operand(tok: str):
    m = re.match(r"^\s*([^()]+)\(([^()]+)\)\s*$", tok)
    if not m:
        raise ValueError(f"Invalid memory operand: '{tok}' (expected imm(reg))")
    return parse_imm(m.group(1)), parse_reg(m.group(2))


def assemble_rv32i(source: str) -> list[int]:
    """2-pass assembler returning a list of 32-bit machine code words."""
    labels = {}
    instructions = []
    pc = 0

    for lineno, raw in enumerate(source.splitlines(), start=1):
        line = re.split(r"[#;]|//", raw, maxsplit=1)[0].strip()
        if not line:
            continue

        # Handle labels (including inline labels like "loop: addi t0, t0, 1")
        while ":" in line:
            lbl, rest = line.split(":", 1)
            lbl = lbl.strip()
            if not lbl:
                raise ValueError(f"Line {lineno}: empty label")
            if lbl in labels:
                raise ValueError(f"Line {lineno}: duplicate label '{lbl}'")
            labels[lbl] = pc
            line = rest.strip()
            if not line:
                break

        if not line:
            continue

        parts = line.split(None, 1)
        op = parts[0].lower()
        ops = [p.strip() for p in parts[1].split(",")] if len(parts) > 1 else []

        # Pseudo-instruction expansion
        if op == "nop":
            instructions.append((lineno, pc, "addi", ["x0", "x0", "0"]))
            pc += 4
        elif op == "mv":
            instructions.append((lineno, pc, "addi", [ops[0], ops[1], "0"]))
            pc += 4
        elif op == "li":
            rd = ops[0]
            val = parse_imm(ops[1])
            if -2048 <= val <= 2047:
                instructions.append((lineno, pc, "addi", [rd, "x0", str(val)]))
                pc += 4
            else:
                upper = (val + 0x800) >> 12
                lower = val - (upper << 12)
                instructions.append((lineno, pc, "lui", [rd, str(upper & 0xFFFFF)]))
                instructions.append((lineno, pc + 4, "addi", [rd, rd, str(lower)]))
                pc += 8
        elif op == "j":
            instructions.append((lineno, pc, "jal", ["x0", ops[0]]))
            pc += 4
        elif op == "ret":
            instructions.append((lineno, pc, "jalr", ["x0", "ra", "0"]))
            pc += 4
        else:
            instructions.append((lineno, pc, op, ops))
            pc += 4

    words = []
    r_type = {
        "add":  (0x0, 0x00), "sub":  (0x0, 0x20),
        "sll":  (0x1, 0x00), "slt":  (0x2, 0x00),
        "sltu": (0x3, 0x00), "xor":  (0x4, 0x00),
        "srl":  (0x5, 0x00), "sra":  (0x5, 0x20),
        "or":   (0x6, 0x00), "and":  (0x7, 0x00),
    }
    i_alu = {
        "addi": 0x0, "slti": 0x2, "sltiu": 0x3,
        "xori": 0x4, "ori":  0x6, "andi":  0x7,
    }
    i_shift = {"slli": (0x1, 0x00), "srli": (0x5, 0x00), "srai": (0x5, 0x20)}
    loads = {"lb": 0x0, "lh": 0x1, "lw": 0x2, "lbu": 0x4, "lhu": 0x5}
    stores = {"sb": 0x0, "sh": 0x1, "sw": 0x2}
    branches = {"beq": 0x0, "bne": 0x1, "blt": 0x4, "bge": 0x5, "bltu": 0x6, "bgeu": 0x7}

    def resolve_target(tok: str, cur_pc: int) -> int:
        return labels[tok] - cur_pc if tok in labels else parse_imm(tok)

    for lineno, cur_pc, op, ops in instructions:
        try:
            if op in r_type:
                f3, f7 = r_type[op]
                w = enc_r(0x33, parse_reg(ops[0]), f3, parse_reg(ops[1]), parse_reg(ops[2]), f7)
            elif op in i_alu:
                w = enc_i(0x13, parse_reg(ops[0]), i_alu[op], parse_reg(ops[1]), parse_imm(ops[2]))
            elif op in i_shift:
                f3, f7 = i_shift[op]
                shamt = parse_imm(ops[2]) & 0x1F
                w = enc_r(0x13, parse_reg(ops[0]), f3, parse_reg(ops[1]), shamt, f7)
            elif op in loads:
                imm, rs1 = parse_mem_operand(ops[1])
                w = enc_i(0x03, parse_reg(ops[0]), loads[op], rs1, imm)
            elif op in stores:
                imm, rs1 = parse_mem_operand(ops[1])
                w = enc_s(0x23, stores[op], rs1, parse_reg(ops[0]), imm)
            elif op in branches:
                off = resolve_target(ops[2], cur_pc)
                w = enc_b(0x63, branches[op], parse_reg(ops[0]), parse_reg(ops[1]), off)
            elif op == "lui":
                w = enc_u(0x37, parse_reg(ops[0]), parse_imm(ops[1]))
            elif op == "auipc":
                w = enc_u(0x17, parse_reg(ops[0]), parse_imm(ops[1]))
            elif op == "jal":
                off = resolve_target(ops[1], cur_pc)
                w = enc_j(0x6F, parse_reg(ops[0]), off)
            elif op == "jalr":
                if len(ops) == 2:
                    imm, rs1 = parse_mem_operand(ops[1])
                    w = enc_i(0x67, parse_reg(ops[0]), 0x0, rs1, imm)
                else:
                    w = enc_i(0x67, parse_reg(ops[0]), 0x0, parse_reg(ops[1]), parse_imm(ops[2]))
            else:
                raise ValueError(f"Unsupported instruction '{op}'")
            words.append(w & 0xFFFFFFFF)
        except Exception as exc:
            raise ValueError(f"Line {lineno} ({op}): {exc}") from exc

    return words


# ---------------------------------------------------------------------------
# Sample Program (Prints "Hi!\r\n01234\n" via UART TX at 0x100)
# ---------------------------------------------------------------------------

SAMPLE_PROGRAM = """\
# Tang Nano 1K RV32I Sample
# UART TX Data:   0x100 (write byte)
# UART TX Status: 0x104 (bit 0 = busy)

    addi s0, zero, 0x100     # s0 = UART base address

    # Print "Hi!\\r\\n"
    addi a0, zero, 'H'
    jal  ra, putc
    addi a0, zero, 'i'
    jal  ra, putc
    addi a0, zero, '!'
    jal  ra, putc
    addi a0, zero, 13
    jal  ra, putc
    addi a0, zero, 10
    jal  ra, putc

    # Loop: print '0' through '4'
    addi t0, zero, '0'
    addi t1, zero, '5'
loop:
    beq  t0, t1, done
    mv   a0, t0
    jal  ra, putc
    addi t0, t0, 1
    j    loop

done:
    addi a0, zero, 10
    jal  ra, putc
halt:
    j    halt

# Subroutine: wait until UART TX idle, then send byte in a0
putc:
    lw   t2, 4(s0)
    bne  t2, zero, putc
    sb   a0, 0(s0)
    ret
"""


# ---------------------------------------------------------------------------
# Desktop IDE GUI
# ---------------------------------------------------------------------------

class RV32IIDE:
    def __init__(self, root: tk.Tk):
        self.root = root
        self.root.title("RV32I IDE — Tang Nano 1K")
        self.root.geometry("960x680")
        self.root.configure(bg="#1e1e1e")

        self.ser = None
        self.rx_running = False
        self.rx_thread = None

        self._build_ui()
        self.refresh_ports()
        self.editor.insert("1.0", SAMPLE_PROGRAM)
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)

    def _build_ui(self):
        # Top toolbar
        bar = tk.Frame(self.root, bg="#2d2d2d", pady=6, padx=8)
        bar.pack(fill=tk.X)

        tk.Label(bar, text="Port:", bg="#2d2d2d", fg="#e0e0e0").pack(side=tk.LEFT, padx=(0, 4))
        self.port_var = tk.StringVar()
        self.port_combo = ttk.Combobox(bar, textvariable=self.port_var, width=18, state="readonly")
        self.port_combo.pack(side=tk.LEFT, padx=(0, 4))

        tk.Button(bar, text="Refresh", command=self.refresh_ports, bg="#3c3c3c", fg="#fff", relief=tk.FLAT, padx=8).pack(side=tk.LEFT, padx=2)
        self.btn_connect = tk.Button(bar, text="Connect", command=self.toggle_connect, bg="#0e639c", fg="#fff", relief=tk.FLAT, padx=10)
        self.btn_connect.pack(side=tk.LEFT, padx=4)

        tk.Button(bar, text="Assemble", command=self.action_assemble, bg="#3c3c3c", fg="#fff", relief=tk.FLAT, padx=10).pack(side=tk.LEFT, padx=4)
        tk.Button(bar, text="Upload & Run", command=self.action_upload, bg="#2ea043", fg="#fff", relief=tk.FLAT, padx=12, font=("Sans", 10, "bold")).pack(side=tk.LEFT, padx=4)

        tk.Button(bar, text="Open", command=self.action_open, bg="#3c3c3c", fg="#fff", relief=tk.FLAT, padx=8).pack(side=tk.RIGHT, padx=2)
        tk.Button(bar, text="Save", command=self.action_save, bg="#3c3c3c", fg="#fff", relief=tk.FLAT, padx=8).pack(side=tk.RIGHT, padx=2)
        tk.Button(bar, text="Clear Monitor", command=self.clear_monitor, bg="#3c3c3c", fg="#fff", relief=tk.FLAT, padx=8).pack(side=tk.RIGHT, padx=6)

        # Split pane: Editor (top) / Serial Monitor (bottom)
        paned = tk.PanedWindow(self.root, orient=tk.VERTICAL, bg="#3c3c3c", sashwidth=5)
        paned.pack(fill=tk.BOTH, expand=True, padx=6, pady=6)

        ed_frame = tk.Frame(paned, bg="#1e1e1e")
        tk.Label(ed_frame, text="RV32I Assembly Editor (max 32 words)", bg="#252526", fg="#cccccc", anchor="w", padx=6, pady=3).pack(fill=tk.X)
        self.editor = scrolledtext.ScrolledText(
            ed_frame, font=("DejaVu Sans Mono", 11),
            bg="#1e1e1e", fg="#d4d4d4", insertbackground="#ffffff",
            undo=True, wrap=tk.NONE
        )
        self.editor.pack(fill=tk.BOTH, expand=True)
        paned.add(ed_frame, height=400)

        mon_frame = tk.Frame(paned, bg="#141414")
        tk.Label(mon_frame, text="Serial Monitor (115200 8N1)", bg="#252526", fg="#cccccc", anchor="w", padx=6, pady=3).pack(fill=tk.X)
        self.monitor = scrolledtext.ScrolledText(
            mon_frame, font=("DejaVu Sans Mono", 10),
            bg="#141414", fg="#7ee787", insertbackground="#ffffff",
            state=tk.DISABLED, wrap=tk.WORD
        )
        self.monitor.pack(fill=tk.BOTH, expand=True)
        paned.add(mon_frame, height=200)

    def log_monitor(self, text: str):
        self.monitor.configure(state=tk.NORMAL)
        self.monitor.insert(tk.END, text)
        self.monitor.see(tk.END)
        self.monitor.configure(state=tk.DISABLED)

    def clear_monitor(self):
        self.monitor.configure(state=tk.NORMAL)
        self.monitor.delete("1.0", tk.END)
        self.monitor.configure(state=tk.DISABLED)

    def refresh_ports(self):
        ports = sorted(p.device for p in serial.tools.list_ports.comports())
        self.port_combo["values"] = ports
        if "/dev/ttyUSB1" in ports:
            self.port_var.set("/dev/ttyUSB1")
        elif ports:
            self.port_var.set(ports[-1])
        else:
            self.port_var.set("")

    def toggle_connect(self):
        if self.ser and self.ser.is_open:
            self.disconnect()
        else:
            self.connect()

    def connect(self):
        port = self.port_var.get()
        if not port:
            messagebox.showwarning("No Port", "Select a serial port first (e.g. /dev/ttyUSB1).")
            return
        try:
            self.ser = serial.Serial(port, 115200, timeout=0.1)
            self.rx_running = True
            self.rx_thread = threading.Thread(target=self._rx_loop, daemon=True)
            self.rx_thread.start()
            self.btn_connect.configure(text="Disconnect", bg="#b62324")
            self.log_monitor(f"[CONNECTED] {port} @ 115200 8N1\n")
        except Exception as exc:
            messagebox.showerror("Connection Error", str(exc))

    def disconnect(self):
        self.rx_running = False
        if self.ser:
            try:
                self.ser.close()
            except Exception:
                pass
            self.ser = None
        self.btn_connect.configure(text="Connect", bg="#0e639c")
        self.log_monitor("[DISCONNECTED]\n")

    def _rx_loop(self):
        while self.rx_running and self.ser and self.ser.is_open:
            try:
                data = self.ser.read(256)
                if data:
                    text = data.decode("latin-1").replace("\r", "")
                    self.root.after(0, self.log_monitor, text)
            except Exception:
                break

    def action_assemble(self):
        try:
            words = assemble_rv32i(self.editor.get("1.0", tk.END))
            self.log_monitor(f"[ASSEMBLED OK] {len(words)} words ({len(words) * 4} bytes)\n")
            if len(words) > 32:
                self.log_monitor(f"[WARNING] Program exceeds 32-word instruction memory ({len(words)} words)!\n")
            return words
        except Exception as exc:
            messagebox.showerror("Assembly Error", str(exc))
            return None

    def action_upload(self):
        words = self.action_assemble()
        if words is None:
            return
        if len(words) > 32:
            messagebox.showerror("Program Too Large", f"Got {len(words)} words; max is 32 words.")
            return
        if not (self.ser and self.ser.is_open):
            self.connect()
            if not (self.ser and self.ser.is_open):
                return

        # Framing protocol: [0x55, 0xAA, num_words, little-endian 32-bit words...]
        payload = bytearray([0x55, 0xAA, len(words)])
        for w in words:
            payload.extend(struct.pack("<I", w))
        csum = 0
        for b in payload[2:]:
            csum ^= b
        payload.append(csum)
        csum = 0
        for b in payload[2:]:
            csum ^= b
        payload.append(csum)

        try:
            self.ser.write(payload)
            self.ser.flush()
            self.log_monitor(f"[UPLOADED] {len(payload)} bytes ({len(words)} words, csum=0x{csum:02X}) -> running...\n")
        except Exception as exc:
            messagebox.showerror("Upload Error", str(exc))

    def action_open(self):
        path = filedialog.askopenfilename(filetypes=[("Assembly Files", "*.s *.asm"), ("All Files", "*.*")])
        if path:
            with open(path, "r", encoding="utf-8") as f:
                self.editor.delete("1.0", tk.END)
                self.editor.insert("1.0", f.read())

    def action_save(self):
        path = filedialog.asksaveasfilename(defaultextension=".s", filetypes=[("Assembly Files", "*.s *.asm"), ("All Files", "*.*")])
        if path:
            with open(path, "w", encoding="utf-8") as f:
                f.write(self.editor.get("1.0", tk.END))

    def on_close(self):
        self.disconnect()
        self.root.destroy()


if __name__ == "__main__":
    root = tk.Tk()
    RV32IIDE(root)
    root.mainloop()
