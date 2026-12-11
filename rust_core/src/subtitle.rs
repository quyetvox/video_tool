#[cfg(feature = "python")]
use pyo3::prelude::*;
#[cfg(feature = "python")]
use pyo3::types::{PyBool, PyDict, PyList};

#[derive(Debug, Clone, PartialEq)]
pub struct TimingSegment {
    pub start: f64,
    pub end: f64,
    pub text: String,
    pub text_secondary: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct SubtitleSegment {
    pub start: f64,
    pub end: f64,
    pub primary_raw: String,
    pub secondary_raw: String,
}

#[derive(Debug, Clone)]
pub struct AssParams {
    pub show_subtitle: Option<bool>,
    pub raw_show_sub_is_exact_false: bool,
    pub show_primary: bool,
    pub show_secondary: bool,
    pub show_box: bool,
    pub order: String,
    pub box_split: bool,
    pub box_gap: i32,
    pub inpaint_region: Option<[f64; 4]>,
    pub burnin_region: Option<[f64; 4]>,
    pub padding_y: f64,
    pub subtitle_primary_region: Option<[f64; 4]>,
    pub subtitle_secondary_region: Option<[f64; 4]>,
    pub video_width: i32,
    pub video_height: i32,
    pub inpaint_engine: String,
    pub manual_font_size: Option<String>,
    pub font_name: String,
    pub font_color: String,
    pub outline_color: String,
    pub sec_font_name: String,
    pub sec_font_scale: f64,
    pub sec_font_color: String,
    pub sec_outline_color: String,
    pub border_width: i32,
    pub border_radius: i32,
    pub bg_opacity: f64,
    pub bg_color: String,
    pub border_color: String,
    pub box_lead_in: f64,
    pub box_lead_out: f64,
    pub box_merge_gap: f64,
    pub is_manual_box: bool,
}

impl Default for AssParams {
    fn default() -> Self {
        Self {
            show_subtitle: Some(true),
            raw_show_sub_is_exact_false: false,
            show_primary: true,
            show_secondary: true,
            show_box: true,
            order: "primary_top".to_string(),
            box_split: true,
            box_gap: 8,
            inpaint_region: None,
            burnin_region: None,
            padding_y: 0.02,
            subtitle_primary_region: None,
            subtitle_secondary_region: None,
            video_width: 1920,
            video_height: 1080,
            inpaint_engine: "box_color".to_string(),
            manual_font_size: None,
            font_name: "Arial".to_string(),
            font_color: "&H00FFFFFF".to_string(),
            outline_color: "&H00000000".to_string(),
            sec_font_name: String::new(),
            sec_font_scale: 0.75,
            sec_font_color: "&H00D0D0D0".to_string(),
            sec_outline_color: "&H00000000".to_string(),
            border_width: 2,
            border_radius: 8,
            bg_opacity: 0.75,
            bg_color: "black".to_string(),
            border_color: "&H40FFFFFF".to_string(),
            box_lead_in: 0.25,
            box_lead_out: 0.15,
            box_merge_gap: 0.8,
            is_manual_box: false,
        }
    }
}

#[inline]
fn round_ties_even_3(val: f64) -> f64 {
    let r = (val * 1000.0).round_ties_even() / 1000.0;
    if r == 0.0 {
        0.0
    } else {
        r
    }
}

/// Pure-Rust implementation of `StepSubtitleTiming._optimize`.
pub fn optimize_subtitle_timing_impl(
    segments: &[TimingSegment],
    char_rate: f64,
    safety_margin: f64,
    fill_gap: bool,
    max_gap_fill: f64,
) -> Vec<f64> {
    let n = segments.len();
    if n == 0 {
        return Vec::new();
    }
    let mut new_ends = Vec::with_capacity(n);

    for i in 0..n {
        let cur = &segments[i];
        let original_end = cur.end;
        let start = cur.start;
        let effective_len = cur.text.chars().count().max(cur.text_secondary.chars().count());
        let ideal_end = start + (1.2_f64).max(effective_len as f64 * char_rate);

        let (cap, gap) = if i + 1 < n {
            let next_start = segments[i + 1].start;
            (Some(next_start - safety_margin), Some(next_start - original_end))
        } else {
            (None, None)
        };

        if let Some(c) = cap {
            if original_end >= c {
                new_ends.push(original_end);
                continue;
            }
        }

        let candidate = if fill_gap && cap.is_some() {
            let c = cap.unwrap();
            if gap.map_or(false, |g| g <= max_gap_fill) {
                c
            } else {
                ideal_end.min(c)
            }
        } else {
            ideal_end
        };

        let mut new_end = original_end.max(candidate);
        if let Some(c) = cap {
            new_end = new_end.min(c);
        }
        new_ends.push(round_ties_even_3(new_end));
    }

    new_ends
}

/// Formats seconds as `HH:MM:SS,mmm` with millisecond -> second -> minute -> hour rollover.
pub fn format_srt_time_impl(seconds: f64) -> String {
    let sec = if seconds.is_nan() || seconds < 0.0 {
        0.0
    } else {
        seconds
    };
    let total_ms = (sec * 1000.0).round_ties_even() as u64;
    let h = total_ms / 3_600_000;
    let m = (total_ms % 3_600_000) / 60_000;
    let s = (total_ms % 60_000) / 1_000;
    let ms = total_ms % 1_000;
    format!("{h:02}:{m:02}:{s:02},{ms:03}")
}

/// Formats seconds as `H:MM:SS.cc` with centisecond -> second -> minute -> hour rollover.
pub fn format_ass_time_impl(seconds: f64) -> String {
    let sec = if seconds.is_nan() || seconds < 0.0 {
        0.0
    } else {
        seconds
    };
    let total_cs = (sec * 100.0).round_ties_even() as u64;
    let h = total_cs / 360_000;
    let m = (total_cs % 360_000) / 6_000;
    let s = (total_cs % 6_000) / 100;
    let cs = total_cs % 100;
    format!("{h}:{m:02}:{s:02}.{cs:02}")
}

/// Pure-Rust implementation of `StepSubtitleGen._make_box_path`.
pub fn make_box_path_impl(w: i32, h: i32, radius: i32) -> String {
    let r = radius.min(h / 2).min(w / 2).max(0);
    if r <= 0 {
        return format!("m 0 0 l {w} 0 l {w} {h} l 0 {h}");
    }
    format!(
        "m {r} 0 l {} 0 b {w} 0 {w} 0 {w} {r} l {w} {} b {w} {h} {w} {h} {} {h} l {r} {h} b 0 {h} 0 {h} 0 {} l 0 {r} b 0 0 0 0 {r} 0",
        w - r,
        h - r,
        w - r,
        h - r
    )
}

/// Converts common color names or hex strings to ASS `&HAABBGGRR` format.
pub fn to_ass_color(color_str: &str, default: &str) -> String {
    if color_str.is_empty() {
        return default.to_string();
    }
    let c = color_str.trim();
    if c.starts_with("&H") || c.starts_with("&h") {
        return c.to_string();
    }
    match c.to_ascii_lowercase().as_str() {
        "white" => return "&H00FFFFFF".to_string(),
        "yellow" => return "&H0000FFFF".to_string(),
        "cyan" => return "&H00FFFF00".to_string(),
        "red" => return "&H000000FF".to_string(),
        "green" => return "&H0000FF00".to_string(),
        "black" => return "&H00000000".to_string(),
        "gold" => return "&H0000D7FF".to_string(),
        "orange" => return "&H0000A5FF".to_string(),
        "transparent" => return "&HFF000000".to_string(),
        "lightgray" => return "&H00D0D0D0".to_string(),
        "gray" => return "&H00808080".to_string(),
        _ => {}
    }
    if c.starts_with('#') && c.len() == 7 && c.is_ascii() {
        let r = &c[1..3];
        let g = &c[3..5];
        let b = &c[5..7];
        return format!("&H00{b}{g}{r}").to_ascii_uppercase();
    }
    default.to_string()
}

/// Pure-Rust implementation of SRT file content generation.
pub fn build_srt_content_impl(
    segments: &[SubtitleSegment],
    show_primary: bool,
    show_secondary: bool,
    order: &str,
) -> String {
    let order_lower = order.to_lowercase();
    let mut srt_blocks = Vec::new();

    for (i, seg) in segments.iter().enumerate() {
        let primary_text = if show_primary {
            seg.primary_raw.trim()
        } else {
            ""
        };
        let secondary_text = if show_secondary {
            seg.secondary_raw.trim()
        } else {
            ""
        };

        let s_start = seg.start;
        let s_end = if seg.end <= s_start {
            s_start + 1.0
        } else {
            seg.end
        };

        let start_str = format_srt_time_impl(s_start);
        let end_str = format_srt_time_impl(s_end);

        let combined_srt = if !primary_text.is_empty() && !secondary_text.is_empty() {
            if order_lower == "secondary_top" {
                format!("{secondary_text}\n{primary_text}")
            } else {
                format!("{primary_text}\n{secondary_text}")
            }
        } else if !primary_text.is_empty() {
            primary_text.to_string()
        } else if !secondary_text.is_empty() {
            secondary_text.to_string()
        } else {
            String::new()
        };

        if !combined_srt.is_empty() {
            srt_blocks.push(format!(
                "{}\n{} --> {}\n{}\n",
                i + 1,
                start_str,
                end_str,
                combined_srt
            ));
        }
    }

    srt_blocks.join("\n")
}

struct AdjustedSegment {
    primary_text: String,
    secondary_text: String,
    start: f64,
    end: f64,
}

/// Pure-Rust implementation of `StepSubtitleGen.run` ASS content generation (Cases A, B1, B2, B3, C).
pub fn build_ass_content_impl(segments: &[SubtitleSegment], params: &AssParams) -> String {
    let mut show_primary = params.show_primary;
    let show_secondary = params.show_secondary;
    let show_box = params.show_box;

    let show_master = if params.raw_show_sub_is_exact_false && show_secondary {
        show_primary = false;
        true
    } else if params.raw_show_sub_is_exact_false && !show_secondary {
        false
    } else {
        params.show_subtitle.unwrap_or(true) && (show_primary || show_secondary)
    };

    if !show_master {
        return String::new();
    }

    let order = params.order.to_lowercase();
    let box_split = params.box_split;
    let box_gap = params.box_gap;

    let mut adjusted_segments = Vec::with_capacity(segments.len());
    for seg in segments {
        let primary_text = if show_primary {
            seg.primary_raw.trim().to_string()
        } else {
            String::new()
        };
        let secondary_text = if show_secondary {
            seg.secondary_raw.trim().to_string()
        } else {
            String::new()
        };
        let s_start = seg.start;
        let s_end = if seg.end <= s_start {
            s_start + 1.0
        } else {
            seg.end
        };
        adjusted_segments.push(AdjustedSegment {
            primary_text,
            secondary_text,
            start: s_start,
            end: s_end,
        });
    }

    let has_secondary =
        adjusted_segments.iter().any(|item| !item.secondary_text.is_empty()) && show_secondary;
    let has_primary =
        adjusted_segments.iter().any(|item| !item.primary_text.is_empty()) && show_primary;

    let box_region: [f64; 4] = if let Some(r) = params.inpaint_region {
        r
    } else if let Some([ry1, rx1, ry2, rx2]) = params.burnin_region {
        [
            (ry1 - params.padding_y).max(0.0),
            rx1,
            (ry2 + params.padding_y).min(1.0),
            rx2,
        ]
    } else {
        [0.75, 0.05, 0.95, 0.95]
    };

    let pri_region = params.subtitle_primary_region.unwrap_or(box_region);
    let has_independent_sec_region = params.subtitle_secondary_region.is_some();

    let video_height = params.video_height;
    let video_width = params.video_width;

    let inpaint_engine = params.inpaint_engine.to_lowercase();
    let is_apple_vision_inpaint =
        inpaint_engine == "apple_vision_inpaint" || inpaint_engine == "apple_vision";

    let mut is_auto_font = match &params.manual_font_size {
        None => true,
        Some(s) => matches!(
            s.trim().to_ascii_lowercase().as_str(),
            "auto" | "none" | "" | "null"
        ),
    };

    let mut font_size: i32 = 24;
    if is_apple_vision_inpaint {
        if !is_auto_font {
            if let Some(raw_str) = &params.manual_font_size {
                if let Ok(raw_fs) = raw_str.trim().parse::<f64>() {
                    let raw_fs_i = raw_fs as i32;
                    font_size = if raw_fs_i > 0 {
                        raw_fs_i.max(10)
                    } else {
                        (video_height as f64 * 0.04) as i32
                    };
                } else {
                    font_size = (video_height as f64 * 0.04) as i32;
                }
            }
        } else {
            font_size = 24.max((video_height as f64 * 0.04) as i32);
        }
        is_auto_font = false;
    } else if !is_auto_font {
        if let Some(raw_str) = &params.manual_font_size {
            if let Ok(raw_fs) = raw_str.trim().parse::<f64>() {
                let raw_fs_i = raw_fs as i32;
                if raw_fs_i <= 0 {
                    is_auto_font = true;
                } else {
                    font_size = raw_fs_i.max(10);
                }
            } else {
                is_auto_font = true;
            }
        }
    }

    if is_auto_font {
        let target_region = box_region;
        let box_h_px = (target_region[2] - target_region[0]).abs() * video_height as f64;
        if has_secondary && !has_independent_sec_region {
            font_size = 16.max(((box_h_px * 0.45) as i32).min((box_h_px * 0.38) as i32));
        } else {
            font_size = 18.max(((box_h_px * 0.65) as i32).min((box_h_px * 0.55) as i32));
        }
    }

    let font_name = if params.font_name.trim().is_empty() {
        "Arial".to_string()
    } else {
        params.font_name.trim().to_string()
    };
    let primary_color = to_ass_color(&params.font_color, "&H00FFFFFF");
    let outline_color = to_ass_color(&params.outline_color, "&H00000000");

    let sec_font_name = if params.sec_font_name.trim().is_empty() {
        font_name.clone()
    } else {
        params.sec_font_name.trim().to_string()
    };
    let sec_font_size = 14.max((font_size as f64 * params.sec_font_scale) as i32);
    let sec_primary_color = to_ass_color(&params.sec_font_color, "&H00D0D0D0");
    let sec_outline_color = to_ass_color(&params.sec_outline_color, "&H00000000");

    let is_box_mode = (inpaint_engine == "box_color" || inpaint_engine == "box") && show_box;
    let border_width = params.border_width;
    let border_radius = params.border_radius;
    let bg_opacity = params.bg_opacity;

    let alpha_val = 0.max(255.min(((1.0 - bg_opacity) * 255.0) as i32));
    let alpha_hex = format!("{alpha_val:02X}");

    let raw_bg_color = params.bg_color.to_lowercase();
    let ass_bg_color = match raw_bg_color.as_str() {
        "white" | "#ffffff" => format!("&H{alpha_hex}FFFFFF"),
        "#1e1e1e" | "0x1e1e1e" => format!("&H{alpha_hex}1E1E1E"),
        "#0f172a" | "0x0f172a" => format!("&H{alpha_hex}2A170F"),
        _ => format!("&H{alpha_hex}000000"),
    };

    let ass_border_color = to_ass_color(&params.border_color, "&H40FFFFFF");

    let [ymin, xmin, ymax, xmax] = pri_region;
    let center_x = (((xmin + xmax) / 2.0) * video_width as f64) as i32;
    let center_y = (((ymin + ymax) / 2.0) * video_height as f64) as i32;

    let margin_l = (xmin * video_width as f64) as i32 + (video_width as f64 * 0.03) as i32;
    let margin_r = ((1.0 - xmax) * video_width as f64) as i32 + (video_width as f64 * 0.03) as i32;

    let box_lead_in = params.box_lead_in;
    let box_lead_out = params.box_lead_out;
    let box_merge_gap = params.box_merge_gap;

    let mut ass_lines = vec![
        "[Script Info]".to_string(),
        "ScriptType: v4.00+".to_string(),
        format!("PlayResX: {video_width}"),
        format!("PlayResY: {video_height}"),
        "WrapStyle: 0".to_string(),
        String::new(),
        "[V4+ Styles]".to_string(),
        "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding".to_string(),
    ];

    if is_box_mode {
        ass_lines.push(format!(
            "Style: SubBox,Arial,{font_size},{ass_bg_color},&H000000FF,{ass_border_color},&H00000000,0,0,0,0,100,100,0,0,1,{border_width},0,5,10,10,10,1"
        ));
        ass_lines.push(format!(
            "Style: SubText,{font_name},{font_size},{primary_color},&H000000FF,{outline_color},&H80000000,1,0,0,0,100,100,0,0,1,1,0,5,{margin_l},{margin_r},10,1"
        ));
        ass_lines.push(format!(
            "Style: SubTextSecondary,{sec_font_name},{sec_font_size},{sec_primary_color},&H000000FF,{sec_outline_color},&H80000000,1,0,0,0,100,100,0,0,1,1,0,5,{margin_l},{margin_r},10,1"
        ));
    } else {
        ass_lines.push(format!(
            "Style: Default,{font_name},{font_size},{primary_color},&H000000FF,{outline_color},&H80000000,1,0,0,0,100,100,0,0,1,2,1,5,{margin_l},{margin_r},10,1"
        ));
        ass_lines.push(format!(
            "Style: SubTextSecondary,{sec_font_name},{sec_font_size},{sec_primary_color},&H000000FF,{sec_outline_color},&H80000000,1,0,0,0,100,100,0,0,1,2,1,5,{margin_l},{margin_r},10,1"
        ));
    }

    ass_lines.push(String::new());
    ass_lines.push("[Events]".to_string());
    ass_lines.push(
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text"
            .to_string(),
    );

    if !show_master || (!has_primary && !has_secondary) {
        return ass_lines.join("\n");
    }

    // Case A: Independent Secondary Region
    if let (Some([s_ymin, s_xmin, s_ymax, s_xmax]), true) =
        (params.subtitle_secondary_region, has_secondary)
    {
        let sec_cx = (((s_xmin + s_xmax) / 2.0) * video_width as f64) as i32;
        let sec_cy = (((s_ymin + s_ymax) / 2.0) * video_height as f64) as i32;
        let sec_bw = 20.max(((s_xmax - s_xmin) * video_width as f64) as i32);
        let sec_bh = 10.max(((s_ymax - s_ymin) * video_height as f64) as i32);

        let pri_bw = 20.max(((xmax - xmin) * video_width as f64) as i32);
        let pri_bh = 10.max(((ymax - ymin) * video_height as f64) as i32);

        for item in &adjusted_segments {
            let p_txt = item.primary_text.replace('\n', "\\N");
            let s_txt = item.secondary_text.replace('\n', "\\N");
            let s_start = item.start;
            let s_end = item.end;
            let start_str = format_ass_time_impl(s_start);
            let end_str = format_ass_time_impl(s_end);
            let b_start_str = format_ass_time_impl((s_start - box_lead_in).max(0.0));
            let b_end_str = format_ass_time_impl(s_end + box_lead_out);

            if is_box_mode {
                if !p_txt.is_empty() && has_primary {
                    let path_p = make_box_path_impl(pri_bw, pri_bh, border_radius);
                    ass_lines.push(format!(
                        "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{center_y})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_p}{{\\p0}}"
                    ));
                }
                if !s_txt.is_empty() && has_secondary {
                    let path_s = make_box_path_impl(sec_bw, sec_bh, border_radius);
                    ass_lines.push(format!(
                        "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({sec_cx},{sec_cy})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_s}{{\\p0}}"
                    ));
                }
            }

            let style_p = if is_box_mode { "SubText" } else { "Default" };
            if !p_txt.is_empty() && has_primary {
                ass_lines.push(format!(
                    "Dialogue: 1,{start_str},{end_str},{style_p},,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{p_txt}"
                ));
            }
            if !s_txt.is_empty() && has_secondary {
                ass_lines.push(format!(
                    "Dialogue: 1,{start_str},{end_str},SubTextSecondary,,0,0,0,,{{\\an5\\pos({sec_cx},{sec_cy})}}{s_txt}"
                ));
            }
        }
    } else if is_box_mode {
        // Case B: Box Mode
        if params.is_manual_box {
            let box_w = 20.max(((xmax - xmin) * video_width as f64) as i32);
            let box_h = 10.max(((ymax - ymin) * video_height as f64) as i32);

            if has_secondary && has_primary {
                // Case B1: Dual Subtitles in Manual Region Mode
                for item in &adjusted_segments {
                    let p_txt = item.primary_text.replace('\n', "\\N");
                    let s_txt = item.secondary_text.replace('\n', "\\N");
                    if p_txt.is_empty() && s_txt.is_empty() {
                        continue;
                    }

                    let num_pri = if p_txt.contains("\\N") {
                        p_txt.split("\\N").count().max(1)
                    } else {
                        1
                    };
                    let num_sec = if s_txt.contains("\\N") {
                        s_txt.split("\\N").count().max(1)
                    } else {
                        1
                    };

                    let lh_pri = font_size as f64 * 1.30;
                    let lh_sec = sec_font_size as f64 * 1.30;
                    let h_pri = num_pri as f64 * lh_pri;
                    let h_sec = num_sec as f64 * lh_sec;
                    let gap = (box_gap as f64 * (video_height as f64 / 1080.0)).max(18.0);
                    let total_h = h_pri + h_sec + gap;

                    let (mut cy_pri, mut cy_sec, mut cy_top, mut cy_bot, h_top, h_bot) =
                        if order == "secondary_top" {
                            let c_sec = (center_y as f64 - (total_h / 2.0) + (h_sec / 2.0)) as i32;
                            let c_pri = (center_y as f64 + (total_h / 2.0) - (h_pri / 2.0)) as i32;
                            (
                                c_pri,
                                c_sec,
                                c_sec,
                                c_pri,
                                (h_sec + 10.0) as i32,
                                (h_pri + 12.0) as i32,
                            )
                        } else {
                            let c_pri = (center_y as f64 - (total_h / 2.0) + (h_pri / 2.0)) as i32;
                            let c_sec = (center_y as f64 + (total_h / 2.0) - (h_sec / 2.0)) as i32;
                            (
                                c_pri,
                                c_sec,
                                c_pri,
                                c_sec,
                                (h_pri + 12.0) as i32,
                                (h_sec + 10.0) as i32,
                            )
                        };

                    let bottom_edge = cy_bot + (h_bot / 2);
                    if bottom_edge > video_height - 12 {
                        let shift_up = bottom_edge - (video_height - 12);
                        cy_top -= shift_up;
                        cy_bot -= shift_up;
                        cy_pri -= shift_up;
                        cy_sec -= shift_up;
                    }
                    let top_edge = cy_top - (h_top / 2);
                    if top_edge < 12 {
                        let shift_down = 12 - top_edge;
                        cy_top += shift_down;
                        cy_bot += shift_down;
                        cy_pri += shift_down;
                        cy_sec += shift_down;
                    }

                    let b_start = (item.start - box_lead_in).max(0.0);
                    let b_end = item.end + box_lead_out;
                    let b_start_str = format_ass_time_impl(b_start);
                    let b_end_str = format_ass_time_impl(b_end);
                    let start_str = format_ass_time_impl(item.start);
                    let end_str = format_ass_time_impl(item.end);

                    if box_split {
                        let path_top = make_box_path_impl(box_w, h_top, border_radius);
                        let path_bot = make_box_path_impl(box_w, h_bot, border_radius);
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{cy_top})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_top}{{\\p0}}"
                        ));
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{cy_bot})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_bot}{{\\p0}}"
                        ));
                        if !p_txt.is_empty() {
                            ass_lines.push(format!(
                                "Dialogue: 1,{start_str},{end_str},SubText,,0,0,0,,{{\\an5\\pos({center_x},{cy_pri})}}{p_txt}"
                            ));
                        }
                        if !s_txt.is_empty() {
                            ass_lines.push(format!(
                                "Dialogue: 1,{start_str},{end_str},SubTextSecondary,,0,0,0,,{{\\an5\\pos({center_x},{cy_sec})}}{s_txt}"
                            ));
                        }
                    } else {
                        let path_box = make_box_path_impl(box_w, box_h, border_radius);
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{center_y})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_box}{{\\p0}}"
                        ));
                        let gap_fs = 14.max((box_gap as f64 * (video_height as f64 / 1080.0)) as i32);
                        let spacer = format!("\\N{{\\fs{gap_fs}\\alpha&HFF&\\bord0\\shad0}}\\h\\N");
                        let combo_txt = if order == "secondary_top" {
                            format!("{{\\rSubTextSecondary}}{s_txt}{spacer}{{\\rSubText}}{p_txt}")
                        } else {
                            format!("{p_txt}{spacer}{{\\rSubTextSecondary}}{s_txt}")
                        };
                        ass_lines.push(format!(
                            "Dialogue: 1,{start_str},{end_str},SubText,,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{combo_txt}"
                        ));
                    }
                }
            } else {
                // Case B2: Single Active Subtitle (Primary OR Secondary only)
                let mut box_blocks: Vec<(f64, f64)> = Vec::new();
                for item in &adjusted_segments {
                    if item.primary_text.is_empty() && item.secondary_text.is_empty() {
                        continue;
                    }
                    let s_start = (item.start - box_lead_in).max(0.0);
                    let s_end = item.end + box_lead_out;
                    if let Some(prev) = box_blocks.last_mut() {
                        if s_start - prev.1 <= box_merge_gap {
                            prev.1 = prev.1.max(s_end);
                        } else {
                            box_blocks.push((s_start, s_end));
                        }
                    } else {
                        box_blocks.push((s_start, s_end));
                    }
                }

                let active_style = if has_secondary && !has_primary {
                    "SubTextSecondary"
                } else {
                    "SubText"
                };
                let path = make_box_path_impl(box_w, box_h, border_radius);
                for &(b_start, b_end) in &box_blocks {
                    let b_start_str = format_ass_time_impl(b_start);
                    let b_end_str = format_ass_time_impl(b_end);
                    ass_lines.push(format!(
                        "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{center_y})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path}{{\\p0}}"
                    ));
                }

                for item in &adjusted_segments {
                    let raw = if has_secondary && !has_primary {
                        &item.secondary_text
                    } else {
                        &item.primary_text
                    };
                    let text_str = raw.replace('\n', "\\N");
                    if text_str.is_empty() {
                        continue;
                    }
                    let start_str = format_ass_time_impl(item.start);
                    let end_str = format_ass_time_impl(item.end);
                    ass_lines.push(format!(
                        "Dialogue: 1,{start_str},{end_str},{active_style},,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{text_str}"
                    ));
                }
            }
        } else {
            // Case B3: Auto-Detect Dynamic Per-Dialogue Sizing
            for item in &adjusted_segments {
                let p_txt = item.primary_text.replace('\n', "\\N");
                let s_txt = item.secondary_text.replace('\n', "\\N");
                if p_txt.is_empty() && s_txt.is_empty() {
                    continue;
                }
                let s_start = item.start;
                let s_end = item.end;
                let start_str = format_ass_time_impl(s_start);
                let end_str = format_ass_time_impl(s_end);
                let b_start_str = format_ass_time_impl((s_start - box_lead_in).max(0.0));
                let b_end_str = format_ass_time_impl(s_end + box_lead_out);

                if !p_txt.is_empty() && !s_txt.is_empty() {
                    let lines_p: Vec<&str> = if p_txt.contains("\\N") {
                        p_txt.split("\\N").collect()
                    } else {
                        vec![p_txt.as_str()]
                    };
                    let lines_s: Vec<&str> = if s_txt.contains("\\N") {
                        s_txt.split("\\N").collect()
                    } else {
                        vec![s_txt.as_str()]
                    };

                    let max_len_p = lines_p.iter().map(|l| l.chars().count()).max().unwrap_or(0);
                    let pad_x_p = 20.max((font_size as f64 * 0.75) as i32);
                    let pad_y_p = 6.max((font_size as f64 * 0.25) as i32);
                    let w_p = (font_size * 3).max(
                        ((video_width as f64 * 0.92) as i32)
                            .min(((max_len_p as f64 * font_size as f64 * 0.58) as i32) + pad_x_p * 2),
                    );
                    let h_p = ((lines_p.len() as f64 * font_size as f64 * 1.35) as i32) + pad_y_p * 2;

                    let max_len_s = lines_s.iter().map(|l| l.chars().count()).max().unwrap_or(0);
                    let pad_x_s = 18.max((sec_font_size as f64 * 0.75) as i32);
                    let pad_y_s = 5.max((sec_font_size as f64 * 0.22) as i32);
                    let w_s = (sec_font_size * 3).max(
                        ((video_width as f64 * 0.92) as i32)
                            .min(((max_len_s as f64 * sec_font_size as f64 * 0.58) as i32) + pad_x_s * 2),
                    );
                    let h_s =
                        ((lines_s.len() as f64 * sec_font_size as f64 * 1.35) as i32) + pad_y_s * 2;

                    let gap = if box_split { box_gap } else { 4 };

                    let (cy_pri, cy_sec) = if order == "secondary_top" {
                        (
                            center_y + (h_p / 2) + (gap / 2),
                            center_y - (h_s / 2) - (gap / 2),
                        )
                    } else {
                        (
                            center_y - (h_p / 2) - (gap / 2),
                            center_y + (h_s / 2) + (gap / 2),
                        )
                    };

                    if box_split {
                        let path_p = make_box_path_impl(w_p, h_p, border_radius);
                        let path_s = make_box_path_impl(w_s, h_s, border_radius);
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{cy_pri})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_p}{{\\p0}}"
                        ));
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{cy_sec})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_s}{{\\p0}}"
                        ));
                    } else {
                        let w_combo = w_p.max(w_s);
                        let h_combo = h_p + h_s + gap;
                        let cy_combo = (cy_pri + cy_sec).div_euclid(2);
                        let path_combo = make_box_path_impl(w_combo, h_combo, border_radius);
                        ass_lines.push(format!(
                            "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{cy_combo})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path_combo}{{\\p0}}"
                        ));
                    }

                    ass_lines.push(format!(
                        "Dialogue: 1,{start_str},{end_str},SubText,,0,0,0,,{{\\an5\\pos({center_x},{cy_pri})}}{p_txt}"
                    ));
                    ass_lines.push(format!(
                        "Dialogue: 1,{start_str},{end_str},SubTextSecondary,,0,0,0,,{{\\an5\\pos({center_x},{cy_sec})}}{s_txt}"
                    ));
                } else {
                    let (active_txt, active_style, active_fsize) = if !p_txt.is_empty() {
                        (p_txt.as_str(), "SubText", font_size)
                    } else {
                        (s_txt.as_str(), "SubTextSecondary", sec_font_size)
                    };
                    let lines: Vec<&str> = if active_txt.contains("\\N") {
                        active_txt.split("\\N").collect()
                    } else {
                        vec![active_txt]
                    };
                    let max_line_len = lines.iter().map(|l| l.chars().count()).max().unwrap_or(1);
                    let num_lines = lines.len();
                    let pad_x = 20.max((active_fsize as f64 * 0.75) as i32);
                    let pad_y = 10.max((active_fsize as f64 * 0.35) as i32);
                    let line_h = (active_fsize as f64 * 1.35) as i32;
                    let box_w = (active_fsize * 3).max(
                        ((video_width as f64 * 0.92) as i32).min(
                            ((max_line_len as f64 * active_fsize as f64 * 0.58) as i32) + pad_x * 2,
                        ),
                    );
                    let box_h = (num_lines as i32 * line_h) + pad_y * 2;
                    let path = make_box_path_impl(box_w, box_h, border_radius);

                    ass_lines.push(format!(
                        "Dialogue: 0,{b_start_str},{b_end_str},SubBox,,0,0,0,,{{\\an5\\pos({center_x},{center_y})\\p1\\bord{border_width}\\3c{ass_border_color}\\1c{ass_bg_color}}}{path}{{\\p0}}"
                    ));
                    ass_lines.push(format!(
                        "Dialogue: 1,{start_str},{end_str},{active_style},,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{active_txt}"
                    ));
                }
            }
        }
    } else {
        // Case C: Non-Box Mode (Direct Outline ASS)
        for item in &adjusted_segments {
            let p_txt = item.primary_text.replace('\n', "\\N");
            let s_txt = item.secondary_text.replace('\n', "\\N");
            if p_txt.is_empty() && s_txt.is_empty() {
                continue;
            }
            let start_str = format_ass_time_impl(item.start);
            let end_str = format_ass_time_impl(item.end);

            if !p_txt.is_empty() && !s_txt.is_empty() {
                let gap_fs = 14.max((box_gap as f64 * (video_height as f64 / 1080.0)) as i32);
                let spacer = format!("\\N{{\\fs{gap_fs}\\alpha&HFF&\\bord0\\shad0}}\\h\\N");
                let combo_txt = if order == "secondary_top" {
                    format!("{{\\rSubTextSecondary}}{s_txt}{spacer}{{\\rDefault}}{p_txt}")
                } else {
                    format!("{p_txt}{spacer}{{\\rSubTextSecondary}}{s_txt}")
                };
                ass_lines.push(format!(
                    "Dialogue: 0,{start_str},{end_str},Default,,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{combo_txt}"
                ));
            } else if !p_txt.is_empty() {
                ass_lines.push(format!(
                    "Dialogue: 0,{start_str},{end_str},Default,,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{p_txt}"
                ));
            } else if !s_txt.is_empty() {
                ass_lines.push(format!(
                    "Dialogue: 0,{start_str},{end_str},SubTextSecondary,,0,0,0,,{{\\an5\\pos({center_x},{center_y})}}{s_txt}"
                ));
            }
        }
    }

    ass_lines.join("\n")
}

#[cfg(feature = "python")]
fn py_dict_get_nonempty_str(dict: &Bound<'_, PyDict>, keys: &[&str]) -> String {
    for &k in keys {
        if let Ok(Some(v)) = dict.get_item(k) {
            if !v.is_none() {
                if let Ok(s) = v.extract::<String>() {
                    if !s.is_empty() {
                        return s;
                    }
                } else if let Ok(s) = v.str() {
                    let st = s.to_string_lossy().into_owned();
                    if !st.is_empty() {
                        return st;
                    }
                }
            }
        }
    }
    String::new()
}

#[cfg(feature = "python")]
fn py_dict_get_f64(dict: &Bound<'_, PyDict>, key: &str, default: f64) -> f64 {
    match dict.get_item(key) {
        Ok(Some(v)) if !v.is_none() => {
            if let Ok(x) = v.extract::<f64>() {
                x
            } else if let Ok(s) = v.extract::<String>() {
                s.trim().parse::<f64>().unwrap_or(default)
            } else {
                default
            }
        }
        _ => default,
    }
}

#[cfg(feature = "python")]
fn py_any_to_safe_int(val: &Bound<'_, PyAny>, default: i32) -> i32 {
    if val.is_none() {
        return default;
    }
    if let Ok(i) = val.extract::<i64>() {
        return i as i32;
    }
    if let Ok(f) = val.extract::<f64>() {
        return f as i32;
    }
    if let Ok(s) = val.str() {
        let st = s.to_string_lossy();
        let trimmed = st.trim().to_ascii_lowercase();
        if matches!(trimmed.as_str(), "auto" | "none" | "" | "null" | "0auto") {
            return default;
        }
        if let Ok(f) = trimmed.parse::<f64>() {
            return f as i32;
        }
    }
    default
}

#[cfg(feature = "python")]
fn py_any_to_safe_float(val: &Bound<'_, PyAny>, default: f64) -> f64 {
    if val.is_none() {
        return default;
    }
    if let Ok(f) = val.extract::<f64>() {
        return f;
    }
    if let Ok(s) = val.str() {
        let st = s.to_string_lossy();
        let trimmed = st.trim().to_ascii_lowercase();
        if matches!(trimmed.as_str(), "auto" | "none" | "" | "null" | "0auto") {
            return default;
        }
        if let Ok(f) = trimmed.parse::<f64>() {
            return f;
        }
    }
    default
}

#[cfg(feature = "python")]
fn py_any_to_region4(val: &Bound<'_, PyAny>) -> Option<[f64; 4]> {
    if val.is_none() {
        return None;
    }
    if let Ok(vec) = val.extract::<Vec<f64>>() {
        if vec.len() == 4 {
            return Some([vec[0], vec[1], vec[2], vec[3]]);
        }
    }
    None
}

#[cfg(feature = "python")]
fn py_get_truthy_any<'py>(dict: &Bound<'py, PyDict>, key: &str) -> Option<Bound<'py, PyAny>> {
    if let Ok(Some(v)) = dict.get_item(key) {
        if v.is_truthy().unwrap_or(false) {
            return Some(v);
        }
    }
    None
}

#[cfg(feature = "python")]
fn py_get_non_none_any<'py>(dict: &Bound<'py, PyDict>, key: &str) -> Option<Bound<'py, PyAny>> {
    if let Ok(Some(v)) = dict.get_item(key) {
        if !v.is_none() {
            return Some(v);
        }
    }
    None
}

#[cfg(feature = "python")]
fn extract_subtitle_segments(segments: &Bound<'_, PyList>) -> PyResult<Vec<SubtitleSegment>> {
    let mut out = Vec::with_capacity(segments.len());
    for item in segments.iter() {
        let dict = item.downcast::<PyDict>()?;
        let primary_raw = py_dict_get_nonempty_str(dict, &["text_vi", "translated_text", "text"]);
        let secondary_raw =
            py_dict_get_nonempty_str(dict, &["text_secondary", "secondary", "secondary_text"]);
        let start = py_dict_get_f64(dict, "start", 0.0);
        let end = py_dict_get_f64(dict, "end", 0.0);
        out.push(SubtitleSegment {
            start,
            end,
            primary_raw: primary_raw.trim().to_string(),
            secondary_raw: secondary_raw.trim().to_string(),
        });
    }
    Ok(out)
}

#[cfg(feature = "python")]
fn extract_ass_params(params: &Bound<'_, PyDict>) -> PyResult<AssParams> {
    let mut out = AssParams::default();

    let sub_cfg = params
        .get_item("subtitle")
        .ok()
        .flatten()
        .and_then(|v| v.downcast_into::<PyDict>().ok());
    let sub_sec_cfg = sub_cfg
        .as_ref()
        .and_then(|d| d.get_item("secondary").ok().flatten())
        .and_then(|v| v.downcast_into::<PyDict>().ok());
    let inpaint_cfg = params
        .get_item("inpaint")
        .ok()
        .flatten()
        .and_then(|v| v.downcast_into::<PyDict>().ok());
    let detect_info = params
        .get_item("detect_info")
        .ok()
        .flatten()
        .and_then(|v| v.downcast_into::<PyDict>().ok());
    let probe_info = params
        .get_item("probe_info")
        .ok()
        .flatten()
        .and_then(|v| v.downcast_into::<PyDict>().ok());

    // show_subtitle / show_primary / show_secondary / show_box
    let raw_show_sub = py_get_non_none_any(params, "show_subtitle")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_non_none_any(d, "show")));
    if let Some(ref v) = raw_show_sub {
        out.raw_show_sub_is_exact_false =
            v.is_instance_of::<PyBool>() && !v.extract::<bool>().unwrap_or(true);
        out.show_subtitle = Some(v.is_truthy().unwrap_or(true));
    } else {
        out.raw_show_sub_is_exact_false = false;
        out.show_subtitle = Some(true);
    }

    let raw_show_pri = py_get_non_none_any(params, "subtitle_show_primary")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_non_none_any(d, "show_primary")));
    out.show_primary = raw_show_pri
        .map(|v| v.is_truthy().unwrap_or(true))
        .unwrap_or(true);

    let raw_show_sec = py_get_non_none_any(params, "subtitle_secondary_show")
        .or_else(|| sub_sec_cfg.as_ref().and_then(|d| py_get_non_none_any(d, "show")));
    out.show_secondary = raw_show_sec
        .map(|v| v.is_truthy().unwrap_or(true))
        .unwrap_or(true);

    let raw_show_box = py_get_non_none_any(params, "inpaint_show_box")
        .or_else(|| inpaint_cfg.as_ref().and_then(|d| py_get_non_none_any(d, "show_box")));
    out.show_box = raw_show_box
        .map(|v| v.is_truthy().unwrap_or(true))
        .unwrap_or(true);

    // order / box_split / box_gap
    if let Some(v) = py_get_truthy_any(params, "subtitle_order")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "order")))
    {
        if let Ok(s) = v.str() {
            out.order = s.to_string_lossy().to_lowercase();
        }
    }

    let raw_box_split = py_get_non_none_any(params, "subtitle_box_split")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_non_none_any(d, "box_split")));
    out.box_split = raw_box_split
        .map(|v| v.is_truthy().unwrap_or(true))
        .unwrap_or(true);

    if let Some(v) = py_get_truthy_any(params, "subtitle_box_gap")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "box_gap")))
    {
        out.box_gap = py_any_to_safe_int(&v, 8);
    }

    // Regions
    let cfg_inpaint_reg = py_get_truthy_any(params, "inpaint_region")
        .and_then(|v| py_any_to_region4(&v));
    let sub_inpaint_reg = inpaint_cfg
        .as_ref()
        .and_then(|d| py_get_truthy_any(d, "region"))
        .and_then(|v| py_any_to_region4(&v));
    out.inpaint_region = cfg_inpaint_reg.or(sub_inpaint_reg);

    out.burnin_region = py_get_truthy_any(params, "burnin_region")
        .or_else(|| {
            detect_info
                .as_ref()
                .and_then(|d| py_get_truthy_any(d, "burnin_region"))
        })
        .and_then(|v| py_any_to_region4(&v));

    if let Some(v) = py_get_truthy_any(params, "blur_box_padding_y")
        .or_else(|| inpaint_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "padding_y")))
    {
        out.padding_y = py_any_to_safe_float(&v, 0.02);
    }

    let cfg_pri_reg = py_get_truthy_any(params, "subtitle_primary_region")
        .and_then(|v| py_any_to_region4(&v));
    out.subtitle_primary_region = cfg_pri_reg
        .or_else(|| {
            py_get_truthy_any(params, "subtitle_region").and_then(|v| py_any_to_region4(&v))
        })
        .or_else(|| {
            sub_cfg
                .as_ref()
                .and_then(|d| py_get_truthy_any(d, "region"))
                .and_then(|v| py_any_to_region4(&v))
        });

    out.subtitle_secondary_region = py_get_truthy_any(params, "subtitle_secondary_region")
        .or_else(|| {
            sub_sec_cfg
                .as_ref()
                .and_then(|d| py_get_truthy_any(d, "region"))
        })
        .and_then(|v| py_any_to_region4(&v));

    // is_manual_box matches line 369: bool(config.get("inpaint_region") or inpaint_cfg.get("region") or config.get("subtitle_primary_region"))
    out.is_manual_box = if let Some(v) = py_get_non_none_any(params, "is_manual_box") {
        v.is_truthy().unwrap_or(false)
    } else {
        out.inpaint_region.is_some() || cfg_pri_reg.is_some()
    };

    // video dimensions
    if let Some(v) = py_get_truthy_any(params, "video_height")
        .or_else(|| probe_info.as_ref().and_then(|d| py_get_truthy_any(d, "height")))
        .or_else(|| py_get_truthy_any(params, "height"))
    {
        out.video_height = py_any_to_safe_int(&v, 1080);
    }
    if let Some(v) = py_get_truthy_any(params, "video_width")
        .or_else(|| probe_info.as_ref().and_then(|d| py_get_truthy_any(d, "width")))
        .or_else(|| py_get_truthy_any(params, "width"))
    {
        out.video_width = py_any_to_safe_int(&v, 1920);
    }

    // inpaint engine
    if let Some(v) = inpaint_cfg
        .as_ref()
        .and_then(|d| py_get_truthy_any(d, "engine"))
        .or_else(|| py_get_truthy_any(params, "inpaint_engine"))
        .or_else(|| {
            if inpaint_cfg.is_none() {
                py_get_truthy_any(params, "inpaint")
            } else {
                None
            }
        })
    {
        if let Ok(s) = v.str() {
            out.inpaint_engine = s.to_string_lossy().to_lowercase();
        }
    }

    // manual font size
    if let Some(v) = py_get_truthy_any(params, "subtitle_font_size")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_size")))
    {
        if let Ok(s) = v.str() {
            out.manual_font_size = Some(s.to_string_lossy().into_owned());
        }
    }

    // Primary font name / colors
    if let Some(v) = py_get_truthy_any(params, "subtitle_font_name")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_name")))
    {
        if let Ok(s) = v.str() {
            out.font_name = s.to_string_lossy().into_owned();
        }
    }
    if let Some(v) = py_get_truthy_any(params, "subtitle_font_color")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_color")))
    {
        if let Ok(s) = v.str() {
            out.font_color = s.to_string_lossy().into_owned();
        }
    }
    if let Some(v) = py_get_truthy_any(params, "subtitle_outline_color")
        .or_else(|| sub_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "outline_color")))
    {
        if let Ok(s) = v.str() {
            out.outline_color = s.to_string_lossy().into_owned();
        }
    }

    // Secondary font name / scale / colors
    if let Some(v) = py_get_truthy_any(params, "subtitle_secondary_font_name")
        .or_else(|| sub_sec_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_name")))
    {
        if let Ok(s) = v.str() {
            out.sec_font_name = s.to_string_lossy().into_owned();
        }
    }
    if let Some(v) = py_get_truthy_any(params, "subtitle_secondary_font_size_scale")
        .or_else(|| sub_sec_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_size_scale")))
    {
        out.sec_font_scale = py_any_to_safe_float(&v, 0.75);
    }
    if let Some(v) = py_get_truthy_any(params, "subtitle_secondary_font_color")
        .or_else(|| sub_sec_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "font_color")))
    {
        if let Ok(s) = v.str() {
            out.sec_font_color = s.to_string_lossy().into_owned();
        }
    }
    if let Some(v) = py_get_truthy_any(params, "subtitle_secondary_outline_color")
        .or_else(|| sub_sec_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "outline_color")))
    {
        if let Ok(s) = v.str() {
            out.sec_outline_color = s.to_string_lossy().into_owned();
        }
    }

    // Box config
    let box_cfg = inpaint_cfg
        .as_ref()
        .and_then(|d| py_get_truthy_any(d, "box"))
        .or_else(|| py_get_truthy_any(params, "inpaint_box"))
        .or_else(|| py_get_truthy_any(params, "box"))
        .and_then(|v| v.downcast_into::<PyDict>().ok());

    if let Some(v) = py_get_truthy_any(params, "inpaint_box_border_width")
        .or_else(|| box_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "border_width")))
    {
        out.border_width = py_any_to_safe_int(&v, 2);
    }
    if let Some(v) = py_get_truthy_any(params, "inpaint_box_border_radius")
        .or_else(|| box_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "border_radius")))
    {
        out.border_radius = py_any_to_safe_int(&v, 8);
    }
    if let Some(v) = py_get_truthy_any(params, "inpaint_box_bg_opacity")
        .or_else(|| box_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "bg_opacity")))
    {
        out.bg_opacity = py_any_to_safe_float(&v, 0.75);
    }
    if let Some(v) = py_get_truthy_any(params, "inpaint_box_bg_color")
        .or_else(|| box_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "bg_color")))
    {
        if let Ok(s) = v.str() {
            out.bg_color = s.to_string_lossy().into_owned();
        }
    }
    if let Some(v) = py_get_truthy_any(params, "inpaint_box_border_color")
        .or_else(|| box_cfg.as_ref().and_then(|d| py_get_truthy_any(d, "border_color")))
    {
        if let Ok(s) = v.str() {
            out.border_color = s.to_string_lossy().into_owned();
        }
    }

    if let Some(v) = py_get_non_none_any(params, "subtitle_box_lead_in") {
        out.box_lead_in = py_any_to_safe_float(&v, 0.25);
    }
    if let Some(v) = py_get_non_none_any(params, "subtitle_box_lead_out") {
        out.box_lead_out = py_any_to_safe_float(&v, 0.15);
    }
    if let Some(v) = py_get_non_none_any(params, "subtitle_max_gap_fill") {
        out.box_merge_gap = py_any_to_safe_float(&v, 0.8);
    }

    Ok(out)
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (segments, char_rate=0.07, safety_margin=0.15, fill_gap=true, max_gap_fill=0.8))]
pub fn optimize_subtitle_timing(
    py: Python<'_>,
    segments: Bound<'_, PyList>,
    char_rate: f64,
    safety_margin: f64,
    fill_gap: bool,
    max_gap_fill: f64,
) -> PyResult<Vec<Py<PyDict>>> {
    if segments.is_empty() {
        return Ok(Vec::new());
    }
    let mut timing_segs = Vec::with_capacity(segments.len());
    let mut dict_copies = Vec::with_capacity(segments.len());

    for item in segments.iter() {
        let dict = item.downcast::<PyDict>()?;
        let start = py_dict_get_f64(dict, "start", 0.0);
        let end = py_dict_get_f64(dict, "end", 0.0);
        let text = py_dict_get_nonempty_str(dict, &["translated_text", "text_vi", "text"]);
        let text_secondary = py_dict_get_nonempty_str(dict, &["text_secondary"]);
        timing_segs.push(TimingSegment {
            start,
            end,
            text,
            text_secondary,
        });
        dict_copies.push(dict.copy()?);
    }

    let new_ends =
        optimize_subtitle_timing_impl(&timing_segs, char_rate, safety_margin, fill_gap, max_gap_fill);
    let mut out = Vec::with_capacity(dict_copies.len());
    for (dict, end_val) in dict_copies.into_iter().zip(new_ends.into_iter()) {
        dict.set_item("end", end_val)?;
        out.push(dict.unbind());
    }
    let _ = py;
    Ok(out)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn format_srt_time(seconds: f64) -> String {
    format_srt_time_impl(seconds)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn format_ass_time(seconds: f64) -> String {
    format_ass_time_impl(seconds)
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (segments, show_primary=true, show_secondary=true, order="primary_top"))]
pub fn build_srt_content(
    segments: Bound<'_, PyList>,
    show_primary: bool,
    show_secondary: bool,
    order: &str,
) -> PyResult<String> {
    let segs = extract_subtitle_segments(&segments)?;
    Ok(build_srt_content_impl(
        &segs,
        show_primary,
        show_secondary,
        order,
    ))
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn make_box_path(w: i32, h: i32, radius: i32) -> String {
    make_box_path_impl(w, h, radius)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn build_ass_content(
    segments: Bound<'_, PyList>,
    params: Bound<'_, PyDict>,
) -> PyResult<String> {
    let segs = extract_subtitle_segments(&segments)?;
    let ass_params = extract_ass_params(&params)?;
    Ok(build_ass_content_impl(&segs, &ass_params))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_time_formatting_rollover() {
        assert_eq!(format_srt_time_impl(0.0), "00:00:00,000");
        assert_eq!(format_srt_time_impl(3661.234), "01:01:01,234");
        assert_eq!(format_srt_time_impl(59.9999), "00:01:00,000");
        assert_eq!(format_srt_time_impl(3599.9999), "01:00:00,000");

        assert_eq!(format_ass_time_impl(0.0), "0:00:00.00");
        assert_eq!(format_ass_time_impl(3661.234), "1:01:01.23");
        assert_eq!(format_ass_time_impl(59.999), "0:01:00.00");
    }

    #[test]
    fn test_make_box_path() {
        assert_eq!(make_box_path_impl(100, 40, 0), "m 0 0 l 100 0 l 100 40 l 0 40");
        assert_eq!(
            make_box_path_impl(100, 40, 8),
            "m 8 0 l 92 0 b 100 0 100 0 100 8 l 100 32 b 100 40 100 40 92 40 l 8 40 b 0 40 0 40 0 32 l 0 8 b 0 0 0 0 8 0"
        );
        // Clamp radius to min(w/2, h/2)
        assert_eq!(
            make_box_path_impl(20, 10, 50),
            "m 5 0 l 15 0 b 20 0 20 0 20 5 l 20 5 b 20 10 20 10 15 10 l 5 10 b 0 10 0 10 0 5 l 0 5 b 0 0 0 0 5 0"
        );
    }

    #[test]
    fn test_optimize_subtitle_timing() {
        let segs = vec![
            TimingSegment {
                start: 0.0,
                end: 1.0,
                text: "Xin chào các bạn nhé!".to_string(), // 21 chars -> ideal 1.47
                text_secondary: "".to_string(),
            },
            TimingSegment {
                start: 1.7,
                end: 2.0,
                text: "Hi".to_string(), // ideal 1.2 -> 2.9
                text_secondary: "".to_string(),
            },
            TimingSegment {
                start: 4.0,
                end: 4.5,
                text: "End".to_string(), // last segment -> 4.0 + 1.2 = 5.2
                text_secondary: "".to_string(),
            },
        ];
        let ends = optimize_subtitle_timing_impl(&segs, 0.07, 0.15, true, 0.8);
        // seg 0: gap = 1.7 - 1.0 = 0.7 <= 0.8 -> fills up to cap = 1.7 - 0.15 = 1.55
        assert_eq!(ends[0], 1.55);
        // seg 1: gap = 4.0 - 2.0 = 2.0 > 0.8 -> ideal_end = 1.7 + 1.2 = 2.9 <= 3.85
        assert_eq!(ends[1], 2.9);
        // seg 2: last segment -> 5.2
        assert_eq!(ends[2], 5.2);
    }

    #[test]
    fn test_build_srt_bilingual() {
        let segs = vec![SubtitleSegment {
            start: 1.0,
            end: 3.5,
            primary_raw: "Xin chào".to_string(),
            secondary_raw: "Hello".to_string(),
        }];
        let srt_pri_top = build_srt_content_impl(&segs, true, true, "primary_top");
        assert_eq!(
            srt_pri_top,
            "1\n00:00:01,000 --> 00:00:03,500\nXin chào\nHello\n"
        );
        let srt_sec_top = build_srt_content_impl(&segs, true, true, "secondary_top");
        assert_eq!(
            srt_sec_top,
            "1\n00:00:01,000 --> 00:00:03,500\nHello\nXin chào\n"
        );
    }

    #[test]
    fn test_build_ass_case_c_non_box() {
        let segs = vec![SubtitleSegment {
            start: 1.0,
            end: 3.0,
            primary_raw: "Chào".to_string(),
            secondary_raw: "".to_string(),
        }];
        let mut params = AssParams::default();
        params.inpaint_engine = "apple_vision_inpaint".to_string();
        let ass = build_ass_content_impl(&segs, &params);
        assert!(ass.contains("Style: Default,Arial,43,&H00FFFFFF"));
        assert!(ass.contains("Dialogue: 0,0:00:01.00,0:00:03.00,Default,,0,0,0,,{\\an5\\pos(960,918)}Chào"));
    }

    #[test]
    fn test_build_ass_case_b1_manual_dual_split() {
        let segs = vec![SubtitleSegment {
            start: 1.0,
            end: 3.0,
            primary_raw: "Xin chào".to_string(),
            secondary_raw: "Hello".to_string(),
        }];
        let mut params = AssParams::default();
        params.inpaint_region = Some([0.8, 0.1, 0.95, 0.9]);
        params.is_manual_box = true;
        params.box_split = true;
        let ass = build_ass_content_impl(&segs, &params);
        assert!(ass.contains("Style: SubBox,Arial,"));
        assert!(ass.contains("Dialogue: 1,0:00:01.00,0:00:03.00,SubText,,0,0,0,,"));
        assert!(ass.contains("Dialogue: 1,0:00:01.00,0:00:03.00,SubTextSecondary,,0,0,0,,"));
    }

    #[test]
    fn test_build_ass_case_a_independent_secondary() {
        let segs = vec![SubtitleSegment {
            start: 1.0,
            end: 3.0,
            primary_raw: "Xin chào".to_string(),
            secondary_raw: "Hello".to_string(),
        }];
        let mut params = AssParams::default();
        params.subtitle_secondary_region = Some([0.1, 0.1, 0.2, 0.9]);
        let ass = build_ass_content_impl(&segs, &params);
        assert!(ass.contains("{\\an5\\pos(960,162)}Hello"));
        assert!(ass.contains("{\\an5\\pos(960,918)}Xin chào"));
    }
}
