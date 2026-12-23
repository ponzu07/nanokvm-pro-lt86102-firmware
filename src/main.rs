//! lt86102.asmを組み立てて、公式の書き込みツールで使える形式のファイルを作る。

use lt86102::asm::{self, SIZE};
use std::{error::Error, fs, path::Path, process::ExitCode};

fn main() -> ExitCode {
    match build(Path::new(env!("CARGO_MANIFEST_DIR"))) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}

fn build(root: &Path) -> Result<(), Box<dyn Error>> {
    let image = asm::assemble(&fs::read_to_string(root.join("lt86102.asm"))?)?.image;

    let out = root.join("build");
    let _ = fs::remove_dir_all(&out);
    fs::create_dir(&out)?;
    // 書き込みツールは、ファイル名の[ ]の中をCRCとして使う
    let path = out.join(format!("lt86102[{:02X}].bin", image[SIZE - 1]));
    let last = image[..SIZE - 1].iter().rposition(|&byte| byte != 0xff);
    let used = last.map_or(0, |last| last + 1).next_multiple_of(256);
    fs::write(&path, &image[..used])?;
    fs::write(out.join("lt86102_full.bin"), &image)?;
    println!("{}を作成", path.display());

    // 元のFWをoriginal.binとして置いてあれば、差を表示する
    if let Ok(original) = fs::read(root.join("original.bin")) {
        println!("元のFWとの差: {}", differences(&original, &image));
    }
    Ok(())
}

fn differences(before: &[u8], after: &[u8]) -> String {
    let mut ranges: Vec<(usize, usize)> = Vec::new();
    for address in (0..SIZE).filter(|&i| before.get(i) != after.get(i)) {
        match ranges.last_mut() {
            Some((_, end)) if address - *end <= 4 => *end = address,
            _ => ranges.push((address, address)),
        }
    }
    if ranges.is_empty() {
        return "なし".into();
    }
    let ranges: Vec<_> = ranges
        .iter()
        .map(|(start, end)| format!("{start:#06x}-{end:#06x}"))
        .collect();
    ranges.join(", ")
}
