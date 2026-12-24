//! 分配チップの周りを再現し、FW全体を電源投入から動かす。

use crate::{
    asm::Program,
    cpu::{Bus, CLOCK, Cpu},
};
use std::collections::VecDeque;

/// PCがつながる受信ポート
const PORT: usize = 2;

/// PCからの映像信号
#[derive(Clone, Copy, PartialEq)]
pub enum Signal {
    None,
    /// クロックはあるが、データを読めない
    Unreadable,
    Good,
}

/// チップの外側。FWからはレジスターとして見える。
#[derive(Clone)]
pub struct Outside {
    /// PCからの5V
    pub power: bool,
    pub signal: Signal,
    /// 出力先のEDID。0はパススルー先のモニター、1はKVMの取り込みチップ。Noneはつながっていない状態。
    pub monitors: [Option<Vec<u8>>; 2],
    /// PCに見せているHPD(接続検知)
    pub hpd: bool,
    pub hpd_drops: usize,
    /// EDIDを読めない間に、HPDを上げていたことがあるか
    pub hpd_without_edid: bool,
    /// PCに見せているEDID
    pub shown_edid: Vec<u8>,
    /// PCの映像の有効ライン数
    pub lines: u16,
    /// DDCで読んだEDIDのうち、FWがまだ受け取っていない分
    ddc: [VecDeque<u8>; 2],
    memory: Vec<u8>,
}

#[derive(Clone)]
pub struct Board {
    cpu: Cpu,
    pub outside: Outside,
    rx_state: usize,
}

impl Board {
    /// モニターを2台つなぎ、PCからの5Vがある状態で電源を入れる
    pub fn new(program: &Program) -> Self {
        let outside = Outside {
            power: true,
            signal: Signal::None,
            monitors: [Some(edid(1)), Some(edid(2))],
            hpd: false,
            hpd_drops: 0,
            hpd_without_edid: false,
            shown_edid: Vec::new(),
            lines: 1440,
            ddc: Default::default(),
            memory: vec![0; 0x10000],
        };
        Self {
            cpu: Cpu::new(program.image.clone()),
            outside,
            rx_state: program.address("rx_state").into(),
        }
    }

    pub fn run(&mut self, seconds: f64) {
        let end = self.cpu.clock + (seconds * CLOCK as f64) as u64;
        while self.cpu.clock < end {
            self.cpu.step(&mut self.outside);
        }
    }

    /// PCの映像をモニターに出しているか
    pub fn showing(&self) -> bool {
        self.outside.memory[self.rx_state + PORT] == 3
    }

    /// FWのデバッグ出力
    pub fn log(&self) -> String {
        String::from_utf8_lossy(&self.cpu.output).replace("\r\n", "\n")
    }
}

/// モニターごとに違う最小限のEDID
pub fn edid(serial: u8) -> Vec<u8> {
    let mut edid = vec![0; 128];
    edid[1..7].fill(0xff);
    edid[12] = serial;
    edid[127] = edid.iter().fold(0, |sum: u8, byte| sum.wrapping_sub(*byte));
    edid
}

impl Outside {
    /// DDCで、FWが指定した範囲のEDIDを読む
    fn read_ddc(&mut self, output: usize) {
        let register = |offset: usize| usize::from(self.memory[[0xeb00, 0xee00][output] + offset]);
        self.ddc[output] = match &self.monitors[output] {
            Some(edid) if register(0x04) == 0xa0 => {
                let start = (register(0x0d) & 0x0f) * 256 + register(0x9d);
                edid.iter()
                    .copied()
                    .skip(start)
                    .take(register(0x9e))
                    .collect()
            }
            _ => VecDeque::new(),
        };
    }
}

impl Bus for Outside {
    fn read(&mut self, address: u16) -> u8 {
        let bit = |number: u8, on: bool| u8::from(on) << number;
        let [monitor0, monitor1] = self.monitors.each_ref().map(Option::is_some);
        let clock = self.signal != Signal::None;
        match address {
            0xe5b3 => bit(3, self.power),
            0xe5b9 => bit(6, monitor0) | bit(2, monitor1),
            0xe5af => bit(0, monitor0) | bit(4, monitor1),
            0xeb30 | 0xee30 => 1, // DDCの読み出しが終わった
            0xe696 => self.lines.to_be_bytes()[0],
            0xe697 => self.lines.to_be_bytes()[1],
            0xebe0 => self.ddc[0].pop_front().unwrap_or(0),
            0xeee0 => self.ddc[1].pop_front().unwrap_or(0),
            // 受信回路は2組あり、どちらを使うかはFWの設定で決まる
            0xe541 => bit(4, clock) | bit(6, clock),
            0xe77e | 0xe77f => bit(7, clock),
            0xe787 | 0xe797 => bit(1, clock),
            0xf264 | 0xf266 | 0xf268 | 0xf364 | 0xf366 | 0xf368 => {
                bit(7, self.signal == Signal::Good)
            }
            _ => self.memory[usize::from(address)],
        }
    }

    fn write(&mut self, address: u16, value: u8) {
        self.memory[usize::from(address)] = value;
        match address {
            0xf045 if value & 0x20 == 0 => self.shown_edid.clear(),
            0xf094 => self.shown_edid.push(value),
            0xeb9f if value == 0x9c => self.read_ddc(0),
            0xee9f if value == 0x9c => self.read_ddc(1),
            0xe3b8 if value & 0x08 != 0 => {
                let hpd = value & 0x04 == 0;
                self.hpd_drops += usize::from(self.hpd && !hpd);
                self.hpd = hpd;
            }
            _ => {}
        }
        // 0xf045のビット5は、FWがポート2のEDIDを書く間だけ下げる
        let edid_ready = self.memory[0xf045] & 0x20 != 0;
        self.hpd_without_edid |= self.hpd && !edid_ready;
    }
}
