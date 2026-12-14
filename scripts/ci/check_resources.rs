//! Local-only checks on an isolated, already configured copy. Emit counts, never script lines.
use ab_glyph::{Font, FontRef};
use anyhow::{Result, ensure};
use siglus_scene_vm::formats::gameexe::{
    GameexeConfig, GameexeDecodeOptions, decode_gameexe_dat_bytes,
};
use siglus_scene_vm::formats::scene_pck::{ScenePck, ScenePckDecodeOptions};
use siglus_scene_vm::resource::{self, ResourceLanguage::*};
use siglus_scene_vm::scene_stream::SceneStream;
use std::{collections::BTreeSet, fs, path::PathBuf};

fn main() -> Result<()> {
    let root = PathBuf::from(
        std::env::args_os()
            .nth(1)
            .expect("isolated resource directory"),
    );
    let zh = SimplifiedChinese;
    let font = FontRef::try_from_slice(include_bytes!(
        "../../assets/fonts/NotoSansCJKsc-Regular.otf"
    ))?;
    let fallback = FontRef::try_from_slice(include_bytes!("../../assets/fonts/default.ttf"))?;
    let config_path = resource::find_initial_gameexe_path_for_language(&root, zh)?;
    let (config_text, _) = decode_gameexe_dat_bytes(
        &fs::read(config_path)?,
        &GameexeDecodeOptions::from_project_dir(&root)?,
    )?;
    let config = GameexeConfig::from_text(&config_text);
    let options = ScenePckDecodeOptions::from_project_dir(&root)?;
    let pack = ScenePck::load_lazy(
        &resource::find_scene_pck_path_for_language(&root, zh)?,
        &options,
    )?;
    let original = ScenePck::load_lazy(
        &resource::find_scene_pck_path_for_language(&root, Original)?,
        &options,
    )?;
    let mut entries = 0;
    for key in ["START_SCENE", "MENU_SCENE"] {
        if let Some(scene) = config
            .get_entry(key)
            .and_then(|entry| entry.item_unquoted(0))
        {
            ensure!(
                pack.find_scene_no(scene.trim().trim_matches('"')).is_some(),
                "missing boot scene"
            );
            entries += 1;
        }
    }
    let mut chars = BTreeSet::new();
    let mut strings = 0u64;
    let mut simplified = 0u64;
    let mut different = 0u64;
    let mut common = 0u64;
    let mut errors = 0u64;
    let count = pack.header.scn_data_cnt.max(pack.header.scn_data_index_cnt) as usize;
    for index in 0..count {
        let (data, range) = pack.scn_data_shared(index)?;
        if range.is_empty() {
            continue;
        }
        let scene =
            SceneStream::new_shared_range_with_string_codec(data, range, pack.string_codec)?;
        if let Some(other) = pack
            .find_scene_name(index)
            .and_then(|n| original.find_scene_no(n))
        {
            common += 1;
            let (jp, jr) = original.scn_data_shared(other)?;
            if &jp[jr] != scene.chunk {
                different += 1;
            }
        }
        for i in 0..scene.header.str_cnt.max(0) as usize {
            let Ok(value) = scene.get_string(i) else {
                errors += 1;
                continue;
            };
            strings += 1;
            if value
                .chars()
                .any(|c| "这说没吗们还过开见东应发让觉为话时对听谁样从该实语读档欢".contains(c))
            {
                simplified += 1;
            }
            chars.extend(
                value
                    .chars()
                    .filter(|ch| !ch.is_control() && !ch.is_whitespace()),
            );
        }
    }
    let missing: Vec<_> = chars
        .iter()
        .copied()
        .filter(|&ch| font.glyph_id(ch).0 == 0 && fallback.glyph_id(ch).0 == 0)
        .map(|c| c as u32)
        .collect();
    let missing_han = missing
        .iter()
        .filter(|&&u| (0x3400..=0x9fff).contains(&u) || (0x20000..=0x323af).contains(&u))
        .count();
    let mut images = 0;
    let mut cuts = 0;
    for file in fs::read_dir(root.join("g00"))? {
        let path = file?.path();
        if !path
            .extension()
            .is_some_and(|e| e.eq_ignore_ascii_case("g01"))
        {
            continue;
        }
        let stem = path.file_stem().unwrap().to_string_lossy();
        let (chosen, _) = resource::find_g00_image_for_language(&root, zh, "", &stem)?;
        ensure!(chosen.extension().unwrap().eq_ignore_ascii_case("g01"));
        let (ja, _) = resource::find_g00_image_for_language(&root, Original, "", &stem)?;
        ensure!(ja.extension().unwrap().eq_ignore_ascii_case("g00"));
        let decoded = siglus_scene_vm::assets::g00::decode_g00(&fs::read(chosen)?)?;
        ensure!(!decoded.frames.is_empty());
        images += 1;
        cuts += decoded.frames.len();
    }
    let (ed, _) = resource::find_mov_path_with_append_dir_language(&root, "", "ED00", zh)?;
    let (op, _) = resource::find_mov_path_with_append_dir_language(&root, "", "OP00", zh)?;
    ensure!(ed.parent().unwrap().ends_with("mov_chs") && op.parent().unwrap().ends_with("mov"));
    println!(
        "{}",
        serde_json::json!({"configured_entries": entries, "scene_count": count,
        "matched_japanese_scene_names": common, "changed_scene_chunks": different,
        "strings": strings, "string_errors": errors, "strings_with_simplified_markers": simplified,
        "distinct_visible_codepoints": chars.len(), "missing_codepoints": missing, "missing_han": missing_han,
        "decoded_g01": images, "decoded_cuts": cuts, "subtitle_movie_route": true, "shared_movie_route": true})
    );
    ensure!(errors == 0 && simplified > 0 && missing_han == 0 && images > 0 && different > 0);
    Ok(())
}
