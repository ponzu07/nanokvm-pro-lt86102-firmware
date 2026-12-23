use lt86102::asm::assemble;

/// 全命令を組み立てた結果が、SDCCの結果と同じになる
#[test]
fn encodes_every_instruction() {
    let program = assemble(include_str!("instructions.asm")).unwrap();
    let expected = include_bytes!("instructions.bin");
    assert_eq!(program.image[0x100..0x100 + expected.len()], *expected);
}

#[test]
fn evaluates_expressions() {
    let source = "base = 0x1234\n .db <base,>base,base-0x1230,<base+1,>base+0x100\n .ascii \"a;b\" ; comment";
    assert_eq!(
        assemble(source).unwrap().image[..8],
        *b"\x34\x12\x04\x35\x13a;b"
    );
}

#[test]
fn reports_mistakes_with_line_numbers() {
    let cases = [
        (
            ".org 0x10\n nop\n .org 0x10",
            "3行目: 0x0010までに収まらず、0x0011まではみ出している",
        ),
        ("nop\n mov a,#0x123", "2行目: 1バイトに収まらない: 0x123"),
        ("mov a,#", "1行目: 未定義の名前: "),
        ("mov a,b,c", "1行目: 使えない命令: mov a,b,c"),
        ("ljmp nowhere", "1行目: 未定義の名前: nowhere"),
        ("here:\nhere: nop", "2行目: 名前が重複: here"),
        ("sjmp 0x82", "1行目: 分岐先が遠すぎる: 0x82"),
        (
            "ajmp 0x800",
            "1行目: ajmpとacallは2KBの区切りを越えられない: 0x800",
        ),
        (".org 0xffff\n nop", "2行目: 64KBに収まらない"),
    ];
    for (source, message) in cases {
        assert_eq!(assemble(source).err().unwrap().to_string(), message);
    }
}
