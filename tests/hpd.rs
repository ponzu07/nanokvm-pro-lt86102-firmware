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
