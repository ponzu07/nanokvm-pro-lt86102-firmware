//! 8051のエミュレーター。命令のほか、FWが使うタイマー0とデバッグ用シリアル出力も再現する。

const SP: u8 = 0x81;
const DPL: u8 = 0x82;
const DPH: u8 = 0x83;
const TCON: u8 = 0x88;
const TL0: u8 = 0x8a;
const TH0: u8 = 0x8c;
const SCON: u8 = 0x98;
const SBUF: u8 = 0x99;
const IE: u8 = 0xa8;
const PSW: u8 = 0xd0;
const ACC: u8 = 0xe0;
const B: u8 = 0xf0;

/// 1秒あたりのクロック数
pub const CLOCK: u64 = 25_000_000;
/// 1マシンサイクルのクロック数。信号がないときにHPDを切る周期から推定した(実機の6.1秒に対して5.7秒になる)。
const CLOCKS_PER_CYCLE: u64 = 6;
/// タイマー0が1つ進むクロック数
const CLOCKS_PER_COUNT: u64 = 12;
/// シリアル出力で1文字(10ビット)を送るクロック数。約9600bps。
const CLOCKS_PER_CHARACTER: u64 = 10 * 32 * 7 * CLOCKS_PER_COUNT;

/// 外部メモリー空間。このチップでは、レジスターもここにある。
pub trait Bus {
    fn read(&mut self, address: u16) -> u8;
    fn write(&mut self, address: u16, value: u8);
}

#[derive(Clone)]
pub struct Cpu {
    pc: u16,
    ram: [u8; 256],
    sfr: [u8; 128],
    code: Vec<u8>,
    /// 起動してからのクロック数
    pub clock: u64,
    /// シリアルに出た文字
    pub output: Vec<u8>,
    sent_at: Option<u64>,
    in_interrupt: bool,
}

/// 読み書きする場所
#[derive(Clone, Copy)]
enum Place {
    Direct(u8),
    Ram(u8),
}

impl Cpu {
    pub fn new(code: Vec<u8>) -> Self {
        let mut sfr = [0; 128];
        sfr[usize::from(SP - 0x80)] = 7;
        Self {
            pc: 0,
            ram: [0; 256],
            sfr,
            code,
            clock: 0,
            output: Vec::new(),
            sent_at: None,
            in_interrupt: false,
        }
    }

    /// 直接番地を読む
    fn get(&self, address: u8) -> u8 {
        match address {
            0..0x80 => self.ram[usize::from(address)],
            PSW => {
                self.sfr[usize::from(PSW - 0x80)] & 0xfe | (self.get(ACC).count_ones() & 1) as u8
            }
            _ => self.sfr[usize::from(address - 0x80)],
        }
    }

    /// 直接番地に書く
    fn set(&mut self, address: u8, value: u8) {
        match address {
            0..0x80 => self.ram[usize::from(address)] = value,
            SBUF => {
                self.output.push(value);
                self.sent_at = Some(self.clock + CLOCKS_PER_CHARACTER);
            }
            _ => self.sfr[usize::from(address - 0x80)] = value,
        }
    }

    /// レジスターr0〜r7
    fn r(&self, number: u8) -> u8 {
        self.ram[usize::from(self.bank() | number)]
    }

    /// 呼び出し元に戻る
    fn ret(&mut self) {
        let high = self.pop();
        let low = self.pop();
        self.pc = u16::from_be_bytes([high, low]);
    }

    fn call(&mut self, address: u16) {
        let [high, low] = self.pc.to_be_bytes();
        self.push(low);
        self.push(high);
        self.pc = address;
    }

    fn bank(&self) -> u8 {
        self.sfr[usize::from(PSW - 0x80)] & 0x18
    }

    fn push(&mut self, value: u8) {
        let sp = self.get(SP).wrapping_add(1);
        self.set(SP, sp);
        self.ram[usize::from(sp)] = value;
    }

    fn pop(&mut self) -> u8 {
        let sp = self.get(SP);
        self.set(SP, sp.wrapping_sub(1));
        self.ram[usize::from(sp)]
    }

    fn a(&self) -> u8 {
        self.get(ACC)
    }

    fn set_a(&mut self, value: u8) {
        self.set(ACC, value);
    }

    fn dptr(&self) -> u16 {
        u16::from_be_bytes([self.get(DPH), self.get(DPL)])
    }

    fn set_dptr(&mut self, value: u16) {
        let [high, low] = value.to_be_bytes();
        self.set(DPH, high);
        self.set(DPL, low);
    }

    fn carry(&self) -> bool {
        self.get(PSW) & 0x80 != 0
    }

    fn set_flag(&mut self, mask: u8, on: bool) {
        let psw = self.get(PSW);
        self.set(PSW, if on { psw | mask } else { psw & !mask });
    }

    fn set_carry(&mut self, on: bool) {
        self.set_flag(0x80, on);
    }

    fn bit(&self, bit: u8) -> bool {
        self.get(bit_byte(bit)) >> (bit & 7) & 1 != 0
    }

    fn set_bit(&mut self, bit: u8, on: bool) {
        let mask = 1 << (bit & 7);
        let byte = self.get(bit_byte(bit));
        self.set(bit_byte(bit), if on { byte | mask } else { byte & !mask });
    }

    fn fetch(&mut self) -> u8 {
        let byte = self.code[usize::from(self.pc)];
        self.pc = self.pc.wrapping_add(1);
        byte
    }

    fn fetch16(&mut self) -> u16 {
        u16::from_be_bytes([self.fetch(), self.fetch()])
    }

    /// 命令コードの下位4ビットが示す場所
    fn place(&mut self, opcode: u8) -> Place {
        match opcode & 0x0f {
            4 => Place::Direct(ACC),
            5 => Place::Direct(self.fetch()),
            n @ (6 | 7) => Place::Ram(self.r(n & 1)),
            n => Place::Ram(self.bank() | n & 7),
        }
    }

    fn load(&self, place: Place) -> u8 {
        match place {
            Place::Direct(address) => self.get(address),
            Place::Ram(address) => self.ram[usize::from(address)],
        }
    }

    fn store(&mut self, place: Place, value: u8) {
        match place {
            Place::Direct(address) => self.set(address, value),
            Place::Ram(address) => self.ram[usize::from(address)] = value,
        }
    }

    /// 演算の右側の値。下位4ビットが4なら即値。
    fn operand(&mut self, opcode: u8) -> u8 {
        if opcode & 0x0f == 4 {
            return self.fetch();
        }
        let place = self.place(opcode);
        self.load(place)
    }

    fn branch(&mut self, taken: bool) {
        let offset = self.fetch() as i8;
        if taken {
            self.pc = self.pc.wrapping_add_signed(offset.into());
        }
    }

    fn add(&mut self, value: u8, carry: bool) {
        let a = self.a();
        let sum = u16::from(a) + u16::from(value) + u16::from(carry);
        let result = sum as u8;
        self.set_carry(sum > 0xff);
        self.set_flag(0x40, (a & 0x0f) + (value & 0x0f) + u8::from(carry) > 0x0f);
        self.set_flag(0x04, !(a ^ value) & (a ^ result) & 0x80 != 0);
        self.set_a(result);
    }

    fn subtract(&mut self, value: u8) {
        let a = self.a();
        let borrow = u8::from(self.carry());
        let result = a.wrapping_sub(value).wrapping_sub(borrow);
        self.set_carry(u16::from(a) < u16::from(value) + u16::from(borrow));
        self.set_flag(0x40, a & 0x0f < (value & 0x0f) + borrow);
        self.set_flag(0x04, (a ^ value) & (a ^ result) & 0x80 != 0);
        self.set_a(result);
    }

    /// 割り込みを受け付けてから、1命令を実行する
    pub fn step(&mut self, bus: &mut impl Bus) {
        if self.sent_at.is_some_and(|at| at <= self.clock) {
            self.sent_at = None;
            self.set(SCON, self.get(SCON) | 0x02);
        }
        if self.get(TCON) & 0x20 != 0 && self.get(IE) & 0x82 == 0x82 && !self.in_interrupt {
            self.in_interrupt = true;
            self.set(TCON, self.get(TCON) & !0x20);
            self.call(0x000b);
            self.elapse(2);
        }
        let opcode = self.fetch();
        self.execute(opcode, bus);
        self.elapse(cycles(opcode));
    }

    fn elapse(&mut self, cycles: u8) {
        let before = self.clock / CLOCKS_PER_COUNT;
        self.clock += u64::from(cycles) * CLOCKS_PER_CYCLE;
        let counts = (self.clock / CLOCKS_PER_COUNT - before) as u16;
        if self.get(TCON) & 0x10 != 0 {
            let (count, overflow) =
                u16::from_be_bytes([self.get(TH0), self.get(TL0)]).overflowing_add(counts);
            let [high, low] = count.to_be_bytes();
            self.set(TH0, high);
            self.set(TL0, low);
            if overflow {
                self.set(TCON, self.get(TCON) | 0x20);
            }
        }
    }

    fn execute(&mut self, opcode: u8, bus: &mut impl Bus) {
        match opcode {
            0x00 => {}
            0x01 | 0x21 | 0x41 | 0x61 | 0x81 | 0xa1 | 0xc1 | 0xe1 => {
                let low = self.fetch();
                self.pc = self.page_address(opcode, low);
            }
            0x11 | 0x31 | 0x51 | 0x71 | 0x91 | 0xb1 | 0xd1 | 0xf1 => {
                let low = self.fetch();
                self.call(self.page_address(opcode, low));
            }
            0x02 => self.pc = self.fetch16(),
            0x12 => {
                let address = self.fetch16();
                self.call(address);
            }
            0x22 => self.ret(),
            0x32 => {
                self.in_interrupt = false;
                self.ret();
            }
            0x73 => self.pc = self.dptr().wrapping_add(self.a().into()),

            0x10 => {
                let bit = self.fetch();
                let on = self.bit(bit);
                if on {
                    self.set_bit(bit, false);
                }
                self.branch(on);
            }
            0x20 | 0x30 => {
                let bit = self.fetch();
                self.branch(self.bit(bit) == (opcode == 0x20));
            }
            0x40 => self.branch(self.carry()),
            0x50 => self.branch(!self.carry()),
            0x60 => self.branch(self.a() == 0),
            0x70 => self.branch(self.a() != 0),
            0x80 => self.branch(true),
            0xb4..=0xbf => {
                let left = match opcode {
                    0xb4 | 0xb5 => self.a(),
                    _ => self.operand(opcode),
                };
                let right = match opcode {
                    0xb5 => self.operand(opcode),
                    _ => self.fetch(),
                };
                self.set_carry(left < right);
                self.branch(left != right);
            }
            0xd5 | 0xd8..=0xdf => {
                let place = self.place(opcode);
                let value = self.load(place).wrapping_sub(1);
                self.store(place, value);
                self.branch(value != 0);
            }

            0x03 => self.set_a(self.a().rotate_right(1)),
            0x23 => self.set_a(self.a().rotate_left(1)),
            0x13 => {
                let a = self.a();
                self.set_a(a >> 1 | u8::from(self.carry()) << 7);
                self.set_carry(a & 1 != 0);
            }
            0x33 => {
                let a = self.a();
                self.set_a(a << 1 | u8::from(self.carry()));
                self.set_carry(a & 0x80 != 0);
            }
            0x04..=0x0f => {
                let place = self.place(opcode);
                self.store(place, self.load(place).wrapping_add(1));
            }
            0x14..=0x1f => {
                let place = self.place(opcode);
                self.store(place, self.load(place).wrapping_sub(1));
            }
            0x24..=0x2f => {
                let value = self.operand(opcode);
                self.add(value, false);
            }
            0x34..=0x3f => {
                let value = self.operand(opcode);
                self.add(value, self.carry());
            }
            0x94..=0x9f => {
                let value = self.operand(opcode);
                self.subtract(value);
            }
            0x44..=0x4f => {
                let value = self.operand(opcode);
                self.set_a(self.a() | value);
            }
            0x54..=0x5f => {
                let value = self.operand(opcode);
                self.set_a(self.a() & value);
            }
            0x64..=0x6f => {
                let value = self.operand(opcode);
                self.set_a(self.a() ^ value);
            }
            0x42 | 0x43 | 0x52 | 0x53 | 0x62 | 0x63 => {
                let address = self.fetch();
                let value = if opcode & 1 == 0 {
                    self.a()
                } else {
                    self.fetch()
                };
                let before = self.get(address);
                self.set(
                    address,
                    match opcode >> 4 {
                        4 => before | value,
                        5 => before & value,
                        _ => before ^ value,
                    },
                );
            }
            0x84 => {
                let (a, b) = (self.a(), self.get(B));
                self.set_carry(false);
                self.set_flag(0x04, b == 0);
                if let (Some(quotient), Some(rest)) = (a.checked_div(b), a.checked_rem(b)) {
                    self.set_a(quotient);
                    self.set(B, rest);
                }
            }
            0xa4 => {
                let [high, low] = (u16::from(self.a()) * u16::from(self.get(B))).to_be_bytes();
                self.set_a(low);
                self.set(B, high);
                self.set_carry(false);
                self.set_flag(0x04, high != 0);
            }
            0xd4 => {
                let mut value = u16::from(self.a());
                if value & 0x0f > 9 || self.get(PSW) & 0x40 != 0 {
                    value += 6;
                }
                if value > 0x9f || self.carry() {
                    value += 0x60;
                }
                self.set_a(value as u8);
                if value > 0xff {
                    self.set_carry(true);
                }
            }
            0xc4 => self.set_a(self.a().rotate_left(4)),
            0xe4 => self.set_a(0),
            0xf4 => self.set_a(!self.a()),

            0x72 | 0x82 | 0xa0 | 0xa2 | 0xb0 => {
                let bit = self.fetch();
                let (carry, bit) = (self.carry(), self.bit(bit));
                self.set_carry(match opcode {
                    0x72 => carry | bit,
                    0x82 => carry & bit,
                    0xa0 => carry | !bit,
                    0xb0 => carry & !bit,
                    _ => bit,
                });
            }
            0x92 | 0xb2 | 0xc2 | 0xd2 => {
                let bit = self.fetch();
                self.set_bit(
                    bit,
                    match opcode {
                        0x92 => self.carry(),
                        0xb2 => !self.bit(bit),
                        _ => opcode == 0xd2,
                    },
                );
            }
            0xb3 => self.set_carry(!self.carry()),
            0xc3 => self.set_carry(false),
            0xd3 => self.set_carry(true),

            0x74..=0x7f => {
                let place = self.place(opcode);
                let value = self.fetch();
                self.store(place, value);
            }
            0x85 => {
                let from = self.fetch();
                let to = self.fetch();
                self.set(to, self.get(from));
            }
            0x86..=0x8f => {
                let place = self.place(opcode);
                let address = self.fetch();
                self.set(address, self.load(place));
            }
            0xa6..=0xaf => {
                let place = self.place(opcode);
                let address = self.fetch();
                self.store(place, self.get(address));
            }
            0xe5..=0xef => {
                let value = self.operand(opcode);
                self.set_a(value);
            }
            0xf5..=0xff => {
                let place = self.place(opcode);
                self.store(place, self.a());
            }
            0xc5..=0xcf => {
                let place = self.place(opcode);
                let value = self.load(place);
                self.store(place, self.a());
                self.set_a(value);
            }
            0xd6 | 0xd7 => {
                let place = self.place(opcode);
                let (a, value) = (self.a(), self.load(place));
                self.store(place, value & 0xf0 | a & 0x0f);
                self.set_a(a & 0xf0 | value & 0x0f);
            }
            0xc0 => {
                let address = self.fetch();
                self.push(self.get(address));
            }
            0xd0 => {
                let address = self.fetch();
                let value = self.pop();
                self.set(address, value);
            }

            0x90 => {
                let value = self.fetch16();
                self.set_dptr(value);
            }
            0xa3 => self.set_dptr(self.dptr().wrapping_add(1)),
            0x83 | 0x93 => {
                let base = if opcode == 0x83 { self.pc } else { self.dptr() };
                self.set_a(self.code[usize::from(base.wrapping_add(self.a().into()))]);
            }
            0xe0 => {
                let value = bus.read(self.dptr());
                self.set_a(value);
            }
            0xe2 | 0xe3 => {
                let value = bus.read(self.r(opcode & 1).into());
                self.set_a(value);
            }
            0xf0 => bus.write(self.dptr(), self.a()),
            0xf2 | 0xf3 => bus.write(self.r(opcode & 1).into(), self.a()),
            0xa5 => panic!(
                "使えない命令コード0xa5(番地{:#06x})",
                self.pc.wrapping_sub(1)
            ),
        }
    }

    fn page_address(&self, opcode: u8, low: u8) -> u16 {
        self.pc & 0xf800 | u16::from(opcode & 0xe0) << 3 | u16::from(low)
    }
}

/// ビットを含むバイトの直接番地
fn bit_byte(bit: u8) -> u8 {
    if bit < 0x80 {
        0x20 + (bit >> 3)
    } else {
        bit & 0xf8
    }
}

/// 命令にかかるマシンサイクル数
fn cycles(opcode: u8) -> u8 {
    match opcode {
        0x84 | 0xa4 => 4,
        0x02
        | 0x10
        | 0x12
        | 0x20
        | 0x22
        | 0x30
        | 0x32
        | 0x40
        | 0x43
        | 0x50
        | 0x53
        | 0x60
        | 0x63
        | 0x70
        | 0x72
        | 0x73
        | 0x75
        | 0x80
        | 0x82
        | 0x83
        | 0x85..=0x90
        | 0x92
        | 0x93
        | 0xa0
        | 0xa3
        | 0xa6..=0xb0
        | 0xb4..=0xc0
        | 0xd0
        | 0xd5
        | 0xd8..=0xe0
        | 0xe2
        | 0xe3
        | 0xf0
        | 0xf2
        | 0xf3 => 2,
        _ if opcode & 0x0f == 1 => 2,
        _ => 1,
    }
}
