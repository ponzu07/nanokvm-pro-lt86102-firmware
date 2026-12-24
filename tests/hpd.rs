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

/// 信号が来ないままなら、1回だけつなぎ直してEDIDを読み直させる
#[test]
fn reconnects_once_when_the_signal_stays_missing() {
    let mut board = showing();
    for _ in 0..2 {
        board.outside.signal = Signal::None;
        board.run(20.0);
        assert_eq!(board.outside.hpd_drops, 0, "{}", board.log());
        board.run(20.0);
        assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
        board.run(300.0);
        assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());
        assert!(board.outside.hpd);

        // 映像が戻れば、次に消えたときにまたつなぎ直す
        board.outside.signal = Signal::Good;
        board.run(1.0);
        assert!(board.showing(), "{}", board.log());
        board.outside.hpd_drops = 0;
    }
}

/// PCの電源を入れ直したら、映像が出ていなくても、またつなぎ直せる
#[test]
fn reconnects_again_after_the_pc_is_power_cycled() {
    let mut board = waiting();
    board.run(60.0);
    assert_eq!(board.outside.hpd_drops, 1, "{}", board.log());

    board.outside.power = false;
    board.run(4.4);
    board.outside.power = true;
    board.run(1.0);
    assert!(board.outside.hpd, "{}", board.log());
    board.outside.hpd_drops = 0;
    board.run(60.0);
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
