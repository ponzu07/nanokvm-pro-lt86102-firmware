//! SDCCのsdas8051と同じ書式を読むアセンブラー。

use std::{collections::HashMap, fmt, sync::LazyLock};

/// フラッシュの大きさ。最後の1バイトにCRCを置く。
pub const SIZE: usize = 0x10000;

// オペランドの記号: i=即値 I=16bit即値 d=直接番地 b=ビット j=相対番地 k=11bit番地 w=16bit番地
const OPCODES: &str = "\
00 nop|01 ajmp k|02 ljmp w|03 rr a|04 inc a|05 inc d|06 inc @r|08 inc r|10 jbc b,j|11 acall k|12 lcall w|13 rrc a
14 dec a|15 dec d|16 dec @r|18 dec r|20 jb b,j|22 ret|23 rl a|24 add a,i|25 add a,d|26 add a,@r|28 add a,r
30 jnb b,j|32 reti|33 rlc a|34 addc a,i|35 addc a,d|36 addc a,@r|38 addc a,r
40 jc j|42 orl d,a|43 orl d,i|44 orl a,i|45 orl a,d|46 orl a,@r|48 orl a,r
50 jnc j|52 anl d,a|53 anl d,i|54 anl a,i|55 anl a,d|56 anl a,@r|58 anl a,r
60 jz j|62 xrl d,a|63 xrl d,i|64 xrl a,i|65 xrl a,d|66 xrl a,@r|68 xrl a,r
70 jnz j|72 orl c,b|73 jmp @a+dptr|74 mov a,i|75 mov d,i|76 mov @r,i|78 mov r,i
80 sjmp j|82 anl c,b|83 movc a,@a+pc|84 div ab|85 mov d,d|86 mov d,@r|88 mov d,r
90 mov dptr,I|92 mov b,c|93 movc a,@a+dptr|94 subb a,i|95 subb a,d|96 subb a,@r|98 subb a,r
a0 orl c,/b|a2 mov c,b|a3 inc dptr|a4 mul ab|a6 mov @r,d|a8 mov r,d
b0 anl c,/b|b2 cpl b|b3 cpl c|b4 cjne a,i,j|b5 cjne a,d,j|b6 cjne @r,i,j|b8 cjne r,i,j
c0 push d|c2 clr b|c3 clr c|c4 swap a|c5 xch a,d|c6 xch a,@r|c8 xch a,r
d0 pop d|d2 setb b|d3 setb c|d4 da a|d5 djnz d,j|d6 xchd a,@r|d8 djnz r,j
e0 movx a,@dptr|e2 movx a,@r|e4 clr a|e5 mov a,d|e6 mov a,@r|e8 mov a,r
f0 movx @dptr,a|f2 movx @r,a|f4 cpl a|f5 mov d,a|f6 mov @r,a|f8 mov r,a";

const REGISTERS: [(&str, i32); 21] = [
    ("p0", 0x80),
    ("sp", 0x81),
    ("dpl", 0x82),
    ("dph", 0x83),
    ("pcon", 0x87),
    ("tcon", 0x88),
    ("tmod", 0x89),
    ("tl0", 0x8a),
    ("tl1", 0x8b),
    ("th0", 0x8c),
    ("th1", 0x8d),
    ("p1", 0x90),
    ("scon", 0x98),
    ("sbuf", 0x99),
    ("p2", 0xa0),
    ("ie", 0xa8),
    ("p3", 0xb0),
    ("ip", 0xb8),
    ("psw", 0xd0),
    ("acc", 0xe0),
    ("b", 0xf0),
];

type Symbols = HashMap<String, i32>;

struct Form {
    opcode: u8,
    operands: Vec<&'static str>,
}

static FORMS: LazyLock<HashMap<&str, Vec<Form>>> = LazyLock::new(|| {
    let mut forms: HashMap<_, Vec<_>> = HashMap::new();
    for entry in OPCODES.split(['|', '\n']) {
        let (opcode, instruction) = entry.split_once(' ').unwrap();
        let (mnemonic, operands) = instruction.split_once(' ').unwrap_or((instruction, ""));
        forms.entry(mnemonic).or_default().push(Form {
            opcode: u8::from_str_radix(opcode, 16).unwrap(),
            operands: operands.split_terminator(',').collect(),
        });
    }
    forms
});

#[derive(Debug)]
pub struct Error {
    line: usize,
    message: String,
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        write!(f, "{}行目: {}", self.line, self.message)
    }
}

impl std::error::Error for Error {}

pub struct Program {
    /// フラッシュの内容64KB。使わない所は0xff。
    pub image: Vec<u8>,
    symbols: Symbols,
}

impl Program {
    /// ソースで付けた名前の番地
    pub fn address(&self, name: &str) -> u16 {
        self.symbols
            .get(name)
            .unwrap_or_else(|| panic!("ソースに{name}がない"))
            .to_owned() as u16
    }
}

/// チップが起動時に確かめるCRC-8(多項式0x31、初期値0)
pub fn crc8(data: &[u8]) -> u8 {
    data.iter().fold(0, |crc, byte| {
        (0..8).fold(crc ^ byte, |crc, _| {
            if crc & 0x80 != 0 {
                crc << 1 ^ 0x31
            } else {
                crc << 1
            }
        })
    })
}

enum Body<'a> {
    Code {
        opcode: u8,
        args: Vec<(&'static str, &'a str)>,
    },
    Data(Vec<&'a str>),
    Text(&'a str),
}

struct Item<'a> {
    line: usize,
    address: usize,
    body: Body<'a>,
}

pub fn assemble(source: &str) -> Result<Program, Error> {
    let mut symbols: Symbols = REGISTERS
        .map(|(name, value)| (name.to_owned(), value))
        .into();
    for (name, value) in REGISTERS
        .iter()
        .filter(|(name, _)| ["acc", "b", "psw", "tcon", "ie", "scon"].contains(name))
    {
        symbols.extend((0..8).map(|bit| (format!("{name}.{bit}"), value + bit)));
    }

    let mut items = Vec::new();
    let mut address = 0;
    for (line, text) in (1..).zip(source.lines()) {
        let body =
            parse(text, &mut address, &mut symbols).map_err(|message| Error { line, message })?;
        if let Some(body) = body {
            let start = address;
            address += body.len();
            items.push(Item {
                line,
                address: start,
                body,
            });
        }
        if address >= SIZE {
            return Err(Error {
                line,
                message: "64KBに収まらない".into(),
            });
        }
    }

    let mut image = vec![0xff; SIZE];
    for Item {
        line,
        address,
        body,
    } in items
    {
        let bytes = body
            .encode(address, &symbols)
            .map_err(|message| Error { line, message })?;
        image[address..address + bytes.len()].copy_from_slice(&bytes);
    }
    image[SIZE - 1] = crc8(&image[..SIZE - 1]);
    Ok(Program { image, symbols })
}

/// 1行を読む。名前を登録し、.orgなら番地を進め、命令かデータがあれば返す。
fn parse<'a>(
    text: &'a str,
    address: &mut usize,
    symbols: &mut Symbols,
) -> Result<Option<Body<'a>>, String> {
    let mut text = strip_comment(text).trim();
    if let Some((name, rest)) = text.split_once(':').filter(|(name, _)| is_name(name)) {
        if symbols.insert(name.to_owned(), *address as i32).is_some() {
            return Err(format!("名前が重複: {name}"));
        }
        text = rest.trim();
    }
    if let Some((name, value)) = text
        .split_once('=')
        .filter(|(name, _)| is_name(name.trim()))
    {
        let value = evaluate(value, symbols)?;
        symbols.insert(name.trim().to_owned(), value);
        return Ok(None);
    }
    let (word, rest) = text.split_once(char::is_whitespace).unwrap_or((text, ""));
    let rest = rest.trim();
    match word {
        "" | ".area" => Ok(None),
        ".org" => {
            let target = evaluate(rest, symbols)? as usize;
            if target < *address {
                return Err(format!(
                    "{target:#06x}までに収まらず、{address:#06x}まではみ出している"
                ));
            }
            *address = target;
            Ok(None)
        }
        ".db" => Ok(Some(Body::Data(rest.split(',').collect()))),
        ".ascii" => Ok(Some(Body::Text(rest.trim_matches('"')))),
        _ => select(word, rest).map(Some),
    }
}

fn strip_comment(text: &str) -> &str {
    let mut quoted = false;
    let end = text.find(|c| {
        quoted ^= c == '"';
        c == ';' && !quoted
    });
    &text[..end.unwrap_or(text.len())]
}

fn is_name(text: &str) -> bool {
    !text.is_empty()
        && !text.starts_with(|c: char| c.is_ascii_digit())
        && text.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

/// 命令とオペランドに合う命令コードを選ぶ
fn select<'a>(mnemonic: &str, operands: &'a str) -> Result<Body<'a>, String> {
    let operands: Vec<_> = operands.split_terminator(',').map(str::trim).collect();
    for form in FORMS
        .get(mnemonic)
        .into_iter()
        .flatten()
        .filter(|form| form.operands.len() == operands.len())
    {
        let matched: Option<Vec<_>> = form
            .operands
            .iter()
            .zip(&operands)
            .map(|(kind, text)| accept(kind, text))
            .collect();
        if let Some(matched) = matched {
            return Ok(Body::Code {
                opcode: form.opcode + matched.iter().map(|(register, _)| register).sum::<u8>(),
                args: matched.into_iter().filter_map(|(_, arg)| arg).collect(),
            });
        }
    }
    Err(format!("使えない命令: {mnemonic} {}", operands.join(",")))
}

type Accepted<'a> = (u8, Option<(&'static str, &'a str)>);

/// オペランドが書式に合えば、レジスター番号と、値を埋め込む式を返す
fn accept<'a>(kind: &'static str, text: &'a str) -> Option<Accepted<'a>> {
    let register = |prefix: &str, count| {
        let number = text.strip_prefix(prefix)?.parse().ok()?;
        (number < count).then_some((number, None))
    };
    match kind {
        "r" => register("r", 8),
        "@r" => register("@r", 2),
        "i" | "I" => Some((0, Some((kind, text.strip_prefix('#')?)))),
        "/b" => Some((0, Some(("b", text.strip_prefix('/')?)))),
        "d" | "b" | "j" | "k" | "w" => {
            let reserved = text.starts_with(['#', '@', '/'])
                || ["a", "c", "ab", "dptr"].contains(&text)
                || register("r", 8).is_some();
            (!reserved).then_some((0, Some((kind, text))))
        }
        _ => (kind == text).then_some((0, None)),
    }
}

impl Body<'_> {
    fn len(&self) -> usize {
        match self {
            Body::Code { args, .. } => {
                1 + args
                    .iter()
                    .map(|(kind, _)| if ["I", "w"].contains(kind) { 2 } else { 1 })
                    .sum::<usize>()
            }
            Body::Data(values) => values.len(),
            Body::Text(text) => text.len(),
        }
    }

    fn encode(&self, address: usize, symbols: &Symbols) -> Result<Vec<u8>, String> {
        let (opcode, args) = match self {
            Body::Code { opcode, args } => (*opcode, args),
            Body::Data(values) => return values.iter().map(|value| byte(value, symbols)).collect(),
            Body::Text(text) => return Ok(text.bytes().collect()),
        };
        let next = (address + self.len()) as i32;
        let mut code = vec![opcode];
        for (kind, text) in args {
            let value = evaluate(text, symbols)?;
            match *kind {
                "j" => {
                    let offset = i8::try_from(value - next)
                        .map_err(|_| format!("分岐先が遠すぎる: {text}"))?;
                    code.push(offset as u8);
                }
                "k" => {
                    if (value ^ next) & 0xf800 != 0 {
                        return Err(format!("ajmpとacallは2KBの区切りを越えられない: {text}"));
                    }
                    code[0] |= (value >> 3 & 0xe0) as u8;
                    code.push(value as u8);
                }
                "I" | "w" => {
                    let value =
                        u16::try_from(value).map_err(|_| format!("2バイトに収まらない: {text}"))?;
                    code.extend(value.to_be_bytes());
                }
                _ => code.push(byte(text, symbols)?),
            }
        }
        if opcode == 0x85 {
            code.swap(1, 2); // この命令だけ、転送元が先に並ぶ
        }
        Ok(code)
    }
}

fn byte(text: &str, symbols: &Symbols) -> Result<u8, String> {
    match evaluate(text, symbols)? {
        value @ -128..=255 => Ok(value as u8),
        _ => Err(format!("1バイトに収まらない: {}", text.trim())),
    }
}

/// 足し算と引き算の式。先頭の<は式全体の下位バイト、>は上位バイトを取り出す。
fn evaluate(text: &str, symbols: &Symbols) -> Result<i32, String> {
    let text = text.trim();
    if let Some(rest) = text.strip_prefix('<') {
        return Ok(evaluate(rest, symbols)? & 0xff);
    }
    if let Some(rest) = text.strip_prefix('>') {
        return Ok(evaluate(rest, symbols)? >> 8 & 0xff);
    }
    let Some(operator) = text.rfind(['+', '-']) else {
        return value(text, symbols);
    };
    let left = if operator == 0 {
        0
    } else {
        evaluate(&text[..operator], symbols)?
    };
    let right = value(text[operator + 1..].trim(), symbols)?;
    Ok(if text[operator..].starts_with('+') {
        left + right
    } else {
        left - right
    })
}

fn value(text: &str, symbols: &Symbols) -> Result<i32, String> {
    let number = match text.strip_prefix("0x") {
        Some(hex) => i32::from_str_radix(hex, 16).ok(),
        None => text.parse().ok(),
    };
    number
        .or_else(|| symbols.get(text).copied())
        .ok_or_else(|| format!("未定義の名前: {text}"))
}
