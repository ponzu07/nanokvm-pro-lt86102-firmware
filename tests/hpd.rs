//! PCに見せるHPD(接続検知)の動きを、FW全体をエミュレーターで動かして確かめる。

use lt86102::{
    asm::{Program, assemble},
    board::{Board, Signal, edid},
};
use std::sync::LazyLock;

static PROGRAM: LazyLock<Program> = LazyLock::new(|| {
    assemble(include_str!("../lt86102.asm")).unwrap_or_else(|error| panic!("{error}"))
});

/// 電源を入れ、PCの信号を待つ状態まで進める
fn waiting() -> Board {
    let mut board = Board::new(&PROGRAM);
    board.run(3.0);
    assert!(board.outside.hpd, "{}", board.log());
    board.outside.hpd_drops = 0;
    board
}

/// PCの映像が映るまで進める
fn showing() -> Board {
    let mut board = waiting();
    board.outside.signal = Signal::Good;
    board.run(1.0);
    assert!(board.showing(), "{}", board.log());
    board
}

#[test]
fn shows_the_pc_after_power_on() {
    showing();
}

/// EDIDを用意する前に接続を見せると、PCはEDIDを読めないまま、読み直さない
#[test]
fn shows_hpd_only_after_the_edid_is_ready() {
    for signal in [Signal::None, Signal::Good] {
        let mut board = Board::new(&PROGRAM);
        board.outside.signal = signal;
        board.run(5.0);
        assert!(board.outside.hpd, "{}", board.log());
        assert!(!board.outside.hpd_without_edid, "{}", board.log());
        assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
    }
}

/// 電源を入れても信号が来ないままなら、1回だけつなぎ直してEDIDを読み直させる
#[test]
fn reconnects_once_when_no_signal_comes_after_power_on() {
    let mut board = waiting();
    board.run(45.0);
    assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
    board.run(30.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
    board.run(300.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
    assert!(board.outside.hpd);
}

/// 画面の休止で信号が消えても、つなぎ直さない
#[test]
fn keeps_hpd_while_the_pc_sleeps() {
    let mut board = showing();
    board.outside.signal = Signal::None;
    board.run(600.0);
    assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
}

/// EDIDを読めなかったPCは低い解像度を出し続けるので、1回だけつなぎ直す
#[test]
fn reconnects_once_when_the_resolution_stays_low() {
    let mut board = showing();
    board.outside.lines = 768;
    board.run(120.0);
    assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
    board.run(90.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
    assert!(board.showing(), "{}", board.log());
    board.run(400.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());

    // 正しい解像度に戻れば、次に低くなったときにまたつなぎ直す
    board.outside.lines = 1440;
    board.run(400.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
    board.outside.lines = 768;
    board.run(210.0);
    assert_eq!(board.outside.hpd_drops, 2, "{}", board.log());
}

fn checksum_is_valid(block: &[u8]) -> bool {
    block
        .iter()
        .fold(0, |sum: u8, byte| sum.wrapping_add(*byte))
        == 0
}

/// KVMが取り込めないモードを、PCに見せない
#[test]
fn hides_modes_the_kvm_cannot_capture() {
    let timing = |clock_10khz: u16| {
        let mut timing = vec![0x55; 18];
        timing[..2].copy_from_slice(&clock_10khz.to_le_bytes());
        timing
    };
    let seal = |block: &mut Vec<u8>| {
        block.resize(127, 0);
        block.push(
            block
                .iter()
                .fold(0, |sum: u8, byte| sum.wrapping_sub(*byte)),
        );
    };
    let mut base = edid(5);
    base.truncate(54);
    base.extend(timing(24150)); // 1440p60
    base.extend(timing(49775)); // 1440p144
    base.extend([
        0, 0, 0, 0xfc, 0, b'T', 10, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32, 32,
    ]);
    base.resize(126, 0);
    base.push(1);
    seal(&mut base);
    let mut extension = vec![2, 3, 14, 0x40, 0x45, 0x90, 4, 47, 63, 97, 0x23, 9, 7, 7];
    extension.extend(timing(59225)); // 1440p144
    extension.extend(timing(14850)); // 1080p60
    extension.extend(timing(34650)); // 1080p144
    seal(&mut extension);

    let mut board = Board::new(&PROGRAM);
    // FWは2つの出力に共通するモードだけを残すので、両方に同じEDIDを持たせる
    board
        .outside
        .monitors
        .fill(Some([base.clone(), extension.clone()].concat()));
    board.run(5.0);
    let shown = &board.outside.shown_edid;
    assert_eq!(shown.len(), 256, "{}", board.log());
    assert!(checksum_is_valid(&shown[..128]) && checksum_is_valid(&shown[128..]));

    let dummy = [&[0, 0, 0, 0x10][..], &[0; 14]].concat();
    assert_eq!(shown[54..72], base[54..72]);
    assert_eq!(shown[72..90], dummy);
    // モニター名などの並びは、FWが入れ替える
    assert!(shown[90..126].chunks(18).any(|part| *part == base[90..108]));
    let shown = &shown[128..];
    assert_eq!(shown[4..14], [0x45, 0x90, 4, 16, 16, 97, 0x23, 9, 7, 7]);
    assert_eq!(shown[14..32], dummy);
    assert_eq!(shown[32..50], extension[32..50]);
    assert_eq!(shown[50..68], dummy);
}

/// PCの電源を入れ直したら、映像が出ていなくても、またつなぎ直せる
#[test]
fn reconnects_again_after_the_pc_is_power_cycled() {
    let mut board = waiting();
    board.run(75.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());

    board.outside.power = false;
    board.run(4.4);
    board.outside.power = true;
    board.run(1.0);
    assert!(board.outside.hpd, "{}", board.log());
    board.outside.hpd_drops = 0;
    board.run(75.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
}

/// クロックがあるのにデータを読めないときは、つなぎ直して復旧を試みる
#[test]
fn reconnects_when_data_is_unreadable() {
    let mut board = waiting();
    board.outside.signal = Signal::Unreadable;
    board.run(60.0);
    assert!(board.outside.hpd_drops > 0, "{}", board.log());

    board.outside.signal = Signal::Good;
    board.run(10.0);
    assert!(board.showing(), "{}", board.log());
}

/// パススルー先のモニターが替わったら、PCに新しいEDIDを読ませるためにつなぎ直す
#[test]
fn reconnects_when_the_monitor_is_replaced() {
    let mut board = showing();
    board.outside.monitors[0] = None;
    board.run(1.0);
    board.outside.monitors[0] = Some(edid(3));
    board.run(10.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
    assert!(board.outside.hpd);
}

/// PCの再起動で信号が消えても、BIOSがモニターを見つけられるようにHPDを上げておく
#[test]
fn keeps_hpd_while_the_pc_reboots() {
    let mut board = showing();
    board.outside.signal = Signal::None;
    board.run(20.0);
    assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());

    board.outside.signal = Signal::Good;
    board.run(1.0);
    assert!(board.showing(), "{}", board.log());
}

/// PCの電源を入れたあとも、信号が来るまでHPDを上げておく
#[test]
fn keeps_hpd_after_the_pc_is_powered_on() {
    let mut board = showing();
    board.outside.signal = Signal::None;
    board.outside.power = false;
    board.run(30.0);
    assert!(!board.outside.hpd, "{}", board.log());

    board.outside.power = true;
    board.run(1.0);
    board.outside.hpd_drops = 0;
    board.run(20.0);
    assert!(board.outside.hpd, "{}", board.log());
    assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
}
