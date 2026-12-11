use std::fs;
use std::io::{Read, Write};
use std::net::TcpListener;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{SystemTime, UNIX_EPOCH};

use sub_video_rust::frame_diff::{
    accumulate_row_activity_impl, detect_subtitle_band_impl, frame_diff_mae_impl,
};
use sub_video_rust::range_dl::{
    deduplicate_urls_impl, download_file_parallel_impl, parse_douyin_url_impl,
    parse_subtitle_lines_impl, probe_range_support_impl,
};
use sub_video_rust::subtitle::{
    build_ass_content_impl, build_srt_content_impl, format_ass_time_impl, format_srt_time_impl,
    make_box_path_impl, optimize_subtitle_timing_impl, to_ass_color, AssParams, SubtitleSegment,
    TimingSegment,
};
use sub_video_rust::vad::{
    detect_voice_vad_pause_pcm_impl, find_peak_voice_window_samples, refine_timestamps_samples,
    VadSegment,
};

fn unique_temp_path(name: &str) -> PathBuf {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    std::env::temp_dir().join(format!("sub_video_parity_{name}_{nanos}"))
}

// ---------------------------------------------------------------------------
// 1. VAD parity tests
// ---------------------------------------------------------------------------

#[test]
fn test_vad_refine_peak_and_pause_parity() {
    let sr = 16000u32;
    let mut samples = vec![0.0004_f32; (5 * sr) as usize];
    for i in (1.2 * sr as f64) as usize..(2.2 * sr as f64) as usize {
        samples[i] = if i % 2 == 0 { 0.45 } else { -0.45 };
    }
    let refined = refine_timestamps_samples(
        &samples,
        sr,
        &[VadSegment {
            start: 1.5,
            end: 3.0,
        }],
    );
    assert_eq!(refined.len(), 1);
    assert!((refined[0].start - 1.15).abs() <= 0.02);
    assert!((refined[0].end - 2.28).abs() <= 0.02);

    let (win_s, win_e, db) = find_peak_voice_window_samples(&samples, sr, 1.0, 0.2);
    assert!((win_s - 1.2).abs() <= 0.25);
    assert!((win_e - win_s - 1.0).abs() < 1e-6);
    assert!(db > -10.0);

    // PCM pause detection
    let n_samples = (4 * sr) as usize;
    let mut pcm = Vec::with_capacity(n_samples * 2);
    for i in 0..n_samples {
        let t = i as f64 / sr as f64;
        let amp: i16 = if (1.4..2.4).contains(&t) {
            15
        } else if i % 2 == 0 {
            10000
        } else {
            -10000
        };
        pcm.extend_from_slice(&amp.to_le_bytes());
    }
    let pause = detect_voice_vad_pause_pcm_impl(&pcm, sr, 5.0, 7.0).unwrap();
    assert!((pause - 6.9).abs() < 0.15, "pause={pause}");
}

// ---------------------------------------------------------------------------
// 2. Subtitle parity tests
// ---------------------------------------------------------------------------

#[test]
fn test_subtitle_timing_formatting_and_ass_parity() {
    assert_eq!(format_srt_time_impl(3661.789), "01:01:01,789");
    assert_eq!(format_srt_time_impl(-5.0), "00:00:00,000");
    assert_eq!(format_ass_time_impl(3661.789), "1:01:01.79");
    assert_eq!(to_ass_color("#112233", "&H00FFFFFF"), "&H00332211");
    assert_eq!(to_ass_color("yellow", "&H00FFFFFF"), "&H0000FFFF");

    let box_path = make_box_path_impl(200, 80, 8);
    assert!(box_path.starts_with("m 8 0 l 192 0"));

    let segs = vec![
        TimingSegment {
            start: 0.0,
            end: 0.8,
            text: "Hello world".to_string(),
            text_secondary: "Xin chao".to_string(),
        },
        TimingSegment {
            start: 1.5,
            end: 2.5,
            text: "Next line".to_string(),
            text_secondary: "".to_string(),
        },
    ];
    let ends = optimize_subtitle_timing_impl(&segs, 0.08, 0.05, true, 0.8);
    assert_eq!(ends.len(), 2);
    // Gap 1.5 - 0.8 = 0.7 <= 0.8 => snaps to 1.5 - 0.05 = 1.45
    assert!((ends[0] - 1.45).abs() < 1e-6);

    let sub_segs = vec![SubtitleSegment {
        start: 0.5,
        end: 2.0,
        primary_raw: "Xin chao".to_string(),
        secondary_raw: "Hello".to_string(),
    }];
    let srt = build_srt_content_impl(&sub_segs, true, true, "primary_top");
    assert!(srt.contains("00:00:00,500 --> 00:00:02,000"));
    assert!(srt.contains("Xin chao\nHello"));

    let ass = build_ass_content_impl(&sub_segs, &AssParams::default());
    assert!(ass.contains("[Script Info]"));
    assert!(ass.contains("Dialogue: 0,"));
    assert!(ass.contains("Dialogue: 1,"));
    assert!(ass.contains("Xin chao"));
}

// ---------------------------------------------------------------------------
// 3. FrameDiff parity tests
// ---------------------------------------------------------------------------

#[test]
fn test_frame_diff_mae_and_errors() {
    let a = vec![10u8, 20, 30, 40];
    let b = vec![14u8, 16, 30, 50];
    // |10-14|=4, |20-16|=4, |30-30|=0, |40-50|=10 => sum=18, mean=4.5
    let mae = frame_diff_mae_impl(&a, &b).unwrap();
    assert!((mae - 4.5).abs() < 1e-9);

    assert!(frame_diff_mae_impl(&[1, 2], &[1]).is_err());
    assert!(frame_diff_mae_impl(&[], &[]).is_err());
}

#[test]
fn test_accumulate_row_activity_and_detect_band_bottom_priority() {
    let w = 20usize;
    let h = 200usize;

    let mut f0 = vec![0u8; w * h];
    let mut f1 = vec![0u8; w * h];
    let mut f2 = vec![0u8; w * h];

    // Top zone band: rows 20..35 (height 15 = 7.5% of 200), moderate activity
    for y in 20..=35 {
        for x in 0..w {
            f1[y * w + x] = 40;
            f2[y * w + x] = 80;
        }
    }
    // Bottom zone band: rows 150..165 (height 15 = 7.5% of 200), strong activity
    for y in 150..=165 {
        for x in 0..w {
            f1[y * w + x] = 100;
            f2[y * w + x] = 220;
        }
    }
    let _ = &mut f0;

    let frames: Vec<&[u8]> = vec![&f0, &f1, &f2];
    let activity = accumulate_row_activity_impl(&frames, w, h).unwrap();
    assert_eq!(activity.len(), h);
    // For row 155: |100-0| + |220-100| = 220 per pixel * 20 px = 4400
    assert!((activity[155] - 4400.0).abs() < 1e-6);

    let band = detect_subtitle_band_impl(&activity, h, 0.02).expect("should detect band");
    // pad_px = max(3, int(200 * 0.02)) = 4 => top=150-4=146 (0.73), bot=165+4=169 (0.845)
    assert!((band[0] - 0.73).abs() < 1e-6, "band={band:?}");
    assert!((band[1] - 0.05).abs() < 1e-6);
    assert!((band[2] - 0.845).abs() < 1e-6, "band={band:?}");
    assert!((band[3] - 0.95).abs() < 1e-6);
}

#[test]
fn test_detect_subtitle_band_top_fallback_and_gap_tolerance() {
    let h = 200usize;
    let mut activity = vec![1.0_f64; h];
    // Cluster in top 30% (rows 18..34) with a 3-row gap (<= gap_tolerance 5)
    for y in 18..=24 {
        activity[y] = 500.0;
    }
    for y in 28..=34 {
        activity[y] = 500.0;
    }

    let band = detect_subtitle_band_impl(&activity, h, 0.02).expect("should detect top cluster");
    // top = 18 - 4 = 14 (0.07), bot = 34 + 4 = 38 (0.19)
    assert!((band[0] - 0.07).abs() < 1e-6, "band={band:?}");
    assert!((band[2] - 0.19).abs() < 1e-6, "band={band:?}");

    // Uniform activity => nothing above mean + 1.2*std => None
    let flat = vec![5.0_f64; h];
    assert!(detect_subtitle_band_impl(&flat, h, 0.02).is_none());
}

// ---------------------------------------------------------------------------
// 4. RangeDownloader & URL parity tests
// ---------------------------------------------------------------------------

#[test]
fn test_parse_douyin_url_strategies_and_dedup() {
    // Strategy A: Snowflake 64-bit ID (ts = 1_750_000_000 -> id = 1_750_000_000 << 32 = 7516192768000000000)
    let id_a = 1_750_000_000_u64 << 32;
    let url_a = format!("https://www.douyin.com/video/{id_a}?br=1200");
    let info_a = parse_douyin_url_impl(&url_a, None).unwrap();
    assert_eq!(info_a.unix_ts, 1_750_000_000);
    assert_eq!(info_a.bitrate, 1200);
    assert!(info_a.filename.ends_with(".mp4"));

    // Strategy B: l=YYYYMMDDHHMMSS...
    let url_b = "https://v5-dy.example.com/abcdef0123456789abcdef0123456789/foo?l=20260816112513010203&br=800";
    let info_b = parse_douyin_url_impl(url_b, None).unwrap();
    assert_eq!(info_b.content_hash, "abcdef0123456789abcdef0123456789");
    assert_eq!(info_b.post_time, "20260816_112513");
    assert_eq!(info_b.bitrate, 800);

    // Strategy C: dy_q=...
    let url_c = "https://v5-dy.example.com/0123456789abcdef0123456789abcdef?dy_q=1700000000&br=1500";
    let info_c = parse_douyin_url_impl(url_c, None).unwrap();
    assert_eq!(info_c.unix_ts, 1_700_000_000);

    // Strategy D: 8-char hex timestamp in segments[1] (1700000000 = 0x6553f100)
    let url_d = "https://v5-dy.example.com/fedcba9876543210fedcba9876543210/6553f100/video.mp4?br=2000";
    let info_d = parse_douyin_url_impl(url_d, None).unwrap();
    assert_eq!(info_d.unix_ts, 0x6553f100);

    // Strategy E: fallback unix ts
    let url_e = "https://cdn.example.com/short/clip.mp4";
    let info_e = parse_douyin_url_impl(url_e, Some(1_710_000_000)).unwrap();
    assert_eq!(info_e.unix_ts, 1_710_000_000);

    // Invalid URLs
    assert!(parse_douyin_url_impl("not-a-url", None).is_none());
    assert!(parse_douyin_url_impl("   ", None).is_none());

    // Deduplication: same content_hash, keeps highest bitrate and sorts chronologically
    let urls = vec![
        "not-valid".to_string(),
        "https://v5-dy.example.com/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/6553f100/v.mp4?br=500"
            .to_string(),
        "https://v5-dy.example.com/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/6553f100/v.mp4?br=2500"
            .to_string(),
        "https://v5-dy.example.com/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/64000000/v.mp4?br=900"
            .to_string(),
    ];
    let (unique, report) = deduplicate_urls_impl(&urls);
    assert_eq!(report.total_raw, 4);
    assert_eq!(report.skipped_parse, 1);
    assert_eq!(report.duplicates_removed, 1);
    assert_eq!(report.unique_to_download, 2);
    // 0x64000000 < 0x6553f100 so bbbb comes first
    assert_eq!(unique[0].content_hash, "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb");
    assert_eq!(unique[1].content_hash, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa");
    assert_eq!(unique[1].bitrate, 2500);
}

#[test]
fn test_parse_subtitle_lines_json3_vtt_srt() {
    let json3 = r#"{
        "events": [
            {"tStartMs": 0, "dDurationMs": 2000, "segs": [{"utf8": "Hello "}, {"utf8": "world\n"}]},
            {"tStartMs": 2500, "dDurationMs": 1500, "segs": [{"utf8": "\n"}]},
            {"tStartMs": 4000, "segs": [{"utf8": "Line two"}]}
        ]
    }"#;
    let j_lines = parse_subtitle_lines_impl(json3, "json3");
    assert_eq!(
        j_lines,
        vec![
            "[0.0s - 2.0s] Hello world",
            "[4.0s - 6.0s] Line two",
        ]
    );

    let vtt = "WEBVTT\n\n00:00:01.000 --> 00:00:03.500\n<c>First</c> line\n\n00:01:02.250 --> 00:01:05.000\nSecond\nline";
    let v_lines = parse_subtitle_lines_impl(vtt, "vtt");
    assert_eq!(
        v_lines,
        vec![
            "[1.0s - 3.5s] First line",
            "[62.2s - 65.0s] Second line",
        ]
    );

    let srt = "1\r\n00:00:00,500 --> 00:00:02,000\r\n<b>Xin chao</b>\r\n\r\n2\r\n00:00:03,000 --> 00:00:04,500\r\nTam biet\r\n";
    let s_lines = parse_subtitle_lines_impl(srt, "srt");
    assert_eq!(
        s_lines,
        vec![
            "[0.5s - 2.0s] Xin chao",
            "[3.0s - 4.5s] Tam biet",
        ]
    );
}

// ---------------------------------------------------------------------------
// 5. Mock HTTP server tests for probe_range_support_impl & download_file_parallel_impl
// ---------------------------------------------------------------------------

enum MockMode {
    RangeSupported(Arc<Vec<u8>>),
    StreamingOnly200(Arc<Vec<u8>>),
    HtmlExpired,
    Head405RangeFallback(Arc<Vec<u8>>),
}

fn spawn_mock_http_server(mode: MockMode) -> (String, Arc<AtomicBool>, thread::JoinHandle<()>) {
    let listener = TcpListener::bind("127.0.0.1:0").expect("bind mock listener");
    listener.set_nonblocking(true).unwrap();
    let addr = listener.local_addr().unwrap();
    let stop = Arc::new(AtomicBool::new(false));
    let stop_clone = stop.clone();
    let mode = Arc::new(mode);

    let handle = thread::spawn(move || {
        while !stop_clone.load(Ordering::Relaxed) {
            match listener.accept() {
                Ok((mut stream, _)) => {
                    let mode_c = mode.clone();
                    thread::spawn(move || {
                        let _ = stream.set_read_timeout(Some(std::time::Duration::from_secs(2)));
                        let mut buf = [0u8; 4096];
                        let n = match stream.read(&mut buf) {
                            Ok(n) if n > 0 => n,
                            _ => return,
                        };
                        let req_str = String::from_utf8_lossy(&buf[..n]);
                        let first_line = req_str.lines().next().unwrap_or("");
                        let is_head = first_line.starts_with("HEAD ");
                        let range_hdr = req_str.lines().find_map(|l| {
                            let lower = l.to_ascii_lowercase();
                            if lower.starts_with("range:") {
                                Some(l[6..].trim().to_string())
                            } else {
                                None
                            }
                        });

                        match &*mode_c {
                            MockMode::HtmlExpired => {
                                let body = b"<html><body>Link expired</body></html>";
                                let resp = format!(
                                    "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                                    body.len()
                                );
                                let _ = stream.write_all(resp.as_bytes());
                                if !is_head {
                                    let _ = stream.write_all(body);
                                }
                            }
                            MockMode::StreamingOnly200(data) => {
                                let resp = format!(
                                    "HTTP/1.1 200 OK\r\nContent-Type: video/mp4\r\nAccept-Ranges: none\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                                    data.len()
                                );
                                let _ = stream.write_all(resp.as_bytes());
                                if !is_head {
                                    let _ = stream.write_all(data);
                                }
                            }
                            MockMode::Head405RangeFallback(data) if is_head => {
                                let resp = "HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                                let _ = stream.write_all(resp.as_bytes());
                            }
                            MockMode::RangeSupported(data) | MockMode::Head405RangeFallback(data) => {
                                let total = data.len();
                                if let Some(r_val) = range_hdr {
                                    if let Some(spec) = r_val.strip_prefix("bytes=") {
                                        let parts: Vec<&str> = spec.split('-').collect();
                                        let start = parts
                                            .first()
                                            .and_then(|s| s.parse::<usize>().ok())
                                            .unwrap_or(0);
                                        let end = parts
                                            .get(1)
                                            .and_then(|s| {
                                                if s.is_empty() {
                                                    None
                                                } else {
                                                    s.parse::<usize>().ok()
                                                }
                                            })
                                            .unwrap_or(total.saturating_sub(1))
                                            .min(total.saturating_sub(1));
                                        let slice = &data[start..=end];
                                        let resp = format!(
                                            "HTTP/1.1 206 Partial Content\r\nContent-Type: video/mp4\r\nAccept-Ranges: bytes\r\nContent-Range: bytes {}-{}/{}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                                            start,
                                            end,
                                            total,
                                            slice.len()
                                        );
                                        let _ = stream.write_all(resp.as_bytes());
                                        if !is_head {
                                            let _ = stream.write_all(slice);
                                        }
                                        return;
                                    }
                                }
                                let resp = format!(
                                    "HTTP/1.1 200 OK\r\nContent-Type: video/mp4\r\nAccept-Ranges: bytes\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                                    total
                                );
                                let _ = stream.write_all(resp.as_bytes());
                                if !is_head {
                                    let _ = stream.write_all(data);
                                }
                            }
                        }
                    });
                }
                Err(ref e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                    thread::sleep(std::time::Duration::from_millis(5));
                }
                Err(_) => break,
            }
        }
    });

    (format!("http://{addr}/video.mp4"), stop, handle)
}

#[test]
fn test_range_probe_and_parallel_206_download() {
    let payload: Vec<u8> = (0..25_000usize).map(|i| (i % 251) as u8).collect();
    let payload_arc = Arc::new(payload.clone());
    let (url, stop, handle) = spawn_mock_http_server(MockMode::RangeSupported(payload_arc));

    let probe = probe_range_support_impl(&url, &[], 5.0);
    assert!(probe.success, "probe failed: {:?}", probe.error);
    assert!(probe.accept_ranges);
    assert_eq!(probe.content_length, Some(25_000));

    let out_path = unique_temp_path("parallel_206.mp4");
    let res = download_file_parallel_impl(
        &url,
        out_path.to_str().unwrap(),
        &[],
        4,
        8192,
        10.0,
        10_000,
    );
    assert!(res.success, "download failed: {:?}", res.error);
    assert_eq!(res.size_bytes, 25_000);
    // 25_000 / 8192 = 4 chunks (8192, 8192, 8192, 424)
    assert_eq!(res.chunks_used, 4);

    let written = fs::read(&out_path).unwrap();
    assert_eq!(written, payload);
    assert!(!PathBuf::from(format!("{}.part", out_path.display())).exists());

    let _ = fs::remove_file(&out_path);
    stop.store(true, Ordering::Relaxed);
    let _ = handle.join();
}

#[test]
fn test_head_405_falls_back_to_range_get_probe() {
    let payload: Vec<u8> = vec![42u8; 16_384];
    let (url, stop, handle) =
        spawn_mock_http_server(MockMode::Head405RangeFallback(Arc::new(payload)));

    let probe = probe_range_support_impl(&url, &[], 5.0);
    assert!(probe.success, "probe failed: {:?}", probe.error);
    assert_eq!(probe.status_code, 206);
    assert!(probe.accept_ranges);
    assert_eq!(probe.content_length, Some(16_384));

    stop.store(true, Ordering::Relaxed);
    let _ = handle.join();
}

#[test]
fn test_streaming_200_fallback_and_min_bytes_check() {
    let payload: Vec<u8> = (0..18_000usize).map(|i| ((i * 7) % 256) as u8).collect();
    let (url, stop, handle) =
        spawn_mock_http_server(MockMode::StreamingOnly200(Arc::new(payload.clone())));

    let out_path = unique_temp_path("streaming_200.mp4");
    let res = download_file_parallel_impl(
        &url,
        out_path.to_str().unwrap(),
        &[],
        4,
        4096,
        10.0,
        10_000,
    );
    assert!(res.success, "streaming download failed: {:?}", res.error);
    assert_eq!(res.chunks_used, 1);
    assert_eq!(res.size_bytes, 18_000);
    assert_eq!(fs::read(&out_path).unwrap(), payload);
    let _ = fs::remove_file(&out_path);

    // min_bytes check failure
    let out_small = unique_temp_path("too_small.mp4");
    let res_small = download_file_parallel_impl(
        &url,
        out_small.to_str().unwrap(),
        &[],
        4,
        4096,
        10.0,
        50_000,
    );
    assert!(!res_small.success);
    assert!(res_small
        .error
        .as_deref()
        .unwrap_or("")
        .contains("File too small"));
    assert!(!out_small.exists());

    stop.store(true, Ordering::Relaxed);
    let _ = handle.join();
}

#[test]
fn test_html_response_rejected() {
    let (url, stop, handle) = spawn_mock_http_server(MockMode::HtmlExpired);

    let out_path = unique_temp_path("expired_html.mp4");
    let res = download_file_parallel_impl(
        &url,
        out_path.to_str().unwrap(),
        &[],
        4,
        8192,
        10.0,
        100,
    );
    assert!(!res.success);
    assert_eq!(
        res.error.as_deref(),
        Some("Got HTML response — link likely expired")
    );
    assert!(!out_path.exists());
    assert!(!PathBuf::from(format!("{}.part", out_path.display())).exists());

    stop.store(true, Ordering::Relaxed);
    let _ = handle.join();
}
