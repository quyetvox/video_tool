use std::collections::HashMap;
use std::fs::{self, File};
use std::io::{BufWriter, Seek, SeekFrom, Write};
use std::path::Path;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use chrono::{Local, NaiveDateTime, TimeZone};
use md5::{Digest, Md5};
use regex::Regex;
use reqwest::header::{HeaderMap, HeaderName, HeaderValue, ACCEPT_RANGES, CONTENT_LENGTH, CONTENT_RANGE, CONTENT_TYPE, RANGE, USER_AGENT};

#[cfg(feature = "python")]
use pyo3::prelude::*;
#[cfg(feature = "python")]
use pyo3::types::{PyDict, PyList};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VideoLinkInfo {
    pub raw_url: String,
    pub content_hash: String,
    pub bitrate: i64,
    pub post_time: String,
    pub unix_ts: i64,
    pub filename: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DuplicateEntry {
    pub kept: String,
    pub removed: String,
    pub reason: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DedupReport {
    pub total_raw: usize,
    pub skipped_parse: usize,
    pub duplicates_removed: usize,
    pub unique_to_download: usize,
    pub duplicates: Vec<DuplicateEntry>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RangeProbeResult {
    pub success: bool,
    pub status_code: u16,
    pub content_length: Option<u64>,
    pub accept_ranges: bool,
    pub content_type: String,
    pub final_url: String,
    pub error: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DownloadResult {
    pub success: bool,
    pub output_path: String,
    pub size_bytes: u64,
    pub chunks_used: usize,
    pub error: Option<String>,
}

fn md5_hex(input: &str) -> String {
    let mut hasher = Md5::new();
    hasher.update(input.as_bytes());
    let digest = hasher.finalize();
    let mut out = String::with_capacity(32);
    for b in digest {
        use std::fmt::Write;
        let _ = write!(out, "{b:02x}");
    }
    out
}

fn percent_decode_query_component(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'+' => {
                out.push(b' ');
                i += 1;
            }
            b'%' if i + 2 < bytes.len() => {
                if let (Some(hi), Some(lo)) = (
                    (bytes[i + 1] as char).to_digit(16),
                    (bytes[i + 2] as char).to_digit(16),
                ) {
                    out.push(((hi << 4) | lo) as u8);
                    i += 3;
                } else {
                    out.push(b'%');
                    i += 1;
                }
            }
            b => {
                out.push(b);
                i += 1;
            }
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn parse_url_parts(url: &str) -> Option<(Vec<&str>, HashMap<String, String>)> {
    let no_frag = url.split('#').next().unwrap_or(url);
    let (before_q, query_opt) = match no_frag.find('?') {
        Some(idx) => (&no_frag[..idx], Some(&no_frag[idx + 1..])),
        None => (no_frag, None),
    };

    let after_scheme = before_q.split_once("://")?.1;
    let path_str = match after_scheme.find('/') {
        Some(idx) => &after_scheme[idx..],
        None => "",
    };

    let segments: Vec<&str> = path_str.split('/').filter(|s| !s.is_empty()).collect();

    let mut qs = HashMap::new();
    if let Some(q) = query_opt {
        for pair in q.split('&') {
            if pair.is_empty() {
                continue;
            }
            if let Some((k, v)) = pair.split_once('=') {
                let key = percent_decode_query_component(k);
                let val = percent_decode_query_component(v);
                qs.entry(key).or_insert(val);
            }
        }
    }

    Some((segments, qs))
}

fn format_local_ts(ts: i64) -> Option<String> {
    Local
        .timestamp_opt(ts, 0)
        .earliest()
        .map(|dt| dt.format("%Y%m%d_%H%M%S").to_string())
}

fn vid_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?:video/|modal_id=|aweme_id=)(\d{18,20})").expect("valid regex"))
}

/// Exact Rust equivalent of `download.py:parse_url` (Strategies A–E).
pub fn parse_douyin_url_impl(url: &str, fallback_unix_ts: Option<i64>) -> Option<VideoLinkInfo> {
    let url = url.trim();
    if url.is_empty() || !url.starts_with("http") {
        return None;
    }

    let (segments, qs) = parse_url_parts(url)?;

    let bitrate = match qs.get("br") {
        Some(raw_br) => raw_br.trim().parse::<i64>().ok()?,
        None => 0,
    };

    let content_hash = if let Some(&first_seg) = segments.first() {
        if first_seg.len() >= 16 {
            first_seg.to_string()
        } else {
            md5_hex(url)
        }
    } else {
        md5_hex(url)
    };
    let short_hash: String = content_hash.chars().take(8).collect();

    let mut unix_ts: Option<i64> = None;
    let mut post_time_str = String::new();

    // Strategy A: Douyin Web Video ID / modal_id (Snowflake 64-bit ID)
    if let Some(caps) = vid_regex().captures(url) {
        if let Some(m) = caps.get(1) {
            if let Ok(vid_int) = m.as_str().parse::<u64>() {
                let ts = (vid_int >> 32) as i64;
                if (1_500_000_000..=2_500_000_000).contains(&ts) {
                    if let Some(fmt) = format_local_ts(ts) {
                        unix_ts = Some(ts);
                        post_time_str = fmt;
                    }
                }
            }
        }
    }

    // Strategy B: Parameter l=YYYYMMDDHHMMSS...
    if unix_ts.is_none() {
        if let Some(log_id) = qs.get("l") {
            if log_id.len() >= 14 && log_id.as_bytes()[..14].iter().all(|b| b.is_ascii_digit()) {
                if let Ok(ndt) = NaiveDateTime::parse_from_str(&log_id[..14], "%Y%m%d%H%M%S") {
                    if let Some(dt) = Local.from_local_datetime(&ndt).earliest() {
                        unix_ts = Some(dt.timestamp());
                        post_time_str = dt.format("%Y%m%d_%H%M%S").to_string();
                    }
                }
            }
        }
    }

    // Strategy C: Parameter dy_q=...
    if unix_ts.is_none() {
        if let Some(dy_q) = qs.get("dy_q") {
            if let Ok(ts) = dy_q.trim().parse::<i64>() {
                if (1_500_000_000..=2_500_000_000).contains(&ts) {
                    if let Some(fmt) = format_local_ts(ts) {
                        unix_ts = Some(ts);
                        post_time_str = fmt;
                    }
                }
            }
        }
    }

    // Strategy D: Hex timestamp in path segment (e.g. /6a8158b3/)
    if unix_ts.is_none() && segments.len() > 1 {
        let hex_cand = segments[1];
        if hex_cand.len() == 8 {
            if let Ok(ts) = i64::from_str_radix(hex_cand, 16) {
                if (1_500_000_000..=2_500_000_000).contains(&ts) {
                    if let Some(fmt) = format_local_ts(ts) {
                        unix_ts = Some(ts);
                        post_time_str = fmt;
                    }
                }
            }
        }
    }

    // Strategy E: Fallback timestamp
    let final_ts = match unix_ts {
        Some(ts) => ts,
        None => {
            let ts = fallback_unix_ts.unwrap_or_else(|| Local::now().timestamp());
            post_time_str = format_local_ts(ts).unwrap_or_else(|| "19700101_000000".to_string());
            ts
        }
    };

    let filename = format!("{post_time_str}_{short_hash}.mp4");

    Some(VideoLinkInfo {
        raw_url: url.to_string(),
        content_hash,
        bitrate,
        post_time: post_time_str,
        unix_ts: final_ts,
        filename,
    })
}

fn truncate_chars(s: &str, max_chars: usize) -> String {
    s.chars().take(max_chars).collect()
}

/// Exact Rust equivalent of `download.py:load_and_deduplicate` operating on a slice of URL strings.
pub fn deduplicate_urls_impl(urls: &[String]) -> (Vec<VideoLinkInfo>, DedupReport) {
    let raw_lines: Vec<&str> = urls
        .iter()
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .collect();
    let total_raw = raw_lines.len();

    let mut parsed = Vec::new();
    let mut skipped_parse = 0usize;
    for line in raw_lines {
        if let Some(info) = parse_douyin_url_impl(line, None) {
            parsed.push(info);
        } else {
            skipped_parse += 1;
        }
    }

    let mut best: HashMap<String, VideoLinkInfo> = HashMap::new();
    let mut duplicates: Vec<DuplicateEntry> = Vec::new();

    for v in parsed {
        if let Some(existing) = best.get(&v.content_hash).cloned() {
            if v.bitrate > existing.bitrate {
                duplicates.push(DuplicateEntry {
                    kept: truncate_chars(&v.raw_url, 80),
                    removed: truncate_chars(&existing.raw_url, 80),
                    reason: format!("lower bitrate ({} < {})", existing.bitrate, v.bitrate),
                });
                best.insert(v.content_hash.clone(), v);
            } else {
                duplicates.push(DuplicateEntry {
                    kept: truncate_chars(&existing.raw_url, 80),
                    removed: truncate_chars(&v.raw_url, 80),
                    reason: format!("lower bitrate ({} <= {})", v.bitrate, existing.bitrate),
                });
            }
        } else {
            best.insert(v.content_hash.clone(), v);
        }
    }

    let mut unique: Vec<VideoLinkInfo> = best.into_values().collect();
    unique.sort_by(|a, b| {
        a.unix_ts
            .cmp(&b.unix_ts)
            .then_with(|| a.content_hash.cmp(&b.content_hash))
    });

    let report = DedupReport {
        total_raw,
        skipped_parse,
        duplicates_removed: duplicates.len(),
        unique_to_download: unique.len(),
        duplicates,
    };
    (unique, report)
}

fn shared_runtime() -> Result<&'static tokio::runtime::Runtime, String> {
    static RT: OnceLock<Result<tokio::runtime::Runtime, String>> = OnceLock::new();
    let res = RT.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(4)
            .enable_all()
            .build()
            .map_err(|e| format!("Failed to build tokio runtime: {e}"))
    });
    match res {
        Ok(rt) => Ok(rt),
        Err(e) => Err(e.clone()),
    }
}

fn build_header_map(headers: &[(String, String)], strip_range: bool) -> HeaderMap {
    let mut map = HeaderMap::new();
    let mut has_ua = false;
    for (k, v) in headers {
        if strip_range && k.eq_ignore_ascii_case("range") {
            continue;
        }
        if k.eq_ignore_ascii_case("user-agent") {
            has_ua = true;
        }
        if let (Ok(name), Ok(val)) = (
            HeaderName::from_bytes(k.as_bytes()),
            HeaderValue::from_str(v),
        ) {
            map.insert(name, val);
        }
    }
    if !has_ua {
        map.insert(USER_AGENT, HeaderValue::from_static("Mozilla/5.0"));
    }
    map
}

fn parse_content_range_total(header_val: &str) -> Option<u64> {
    // Format: "bytes 0-0/12345" or "bytes */12345"
    let slash_pos = header_val.rfind('/')?;
    let total_str = header_val[slash_pos + 1..].trim();
    if total_str == "*" {
        return None;
    }
    total_str.parse::<u64>().ok()
}

fn parse_content_length(headers: &HeaderMap) -> Option<u64> {
    headers
        .get(CONTENT_LENGTH)
        .and_then(|v| v.to_str().ok())
        .and_then(|s| s.trim().parse::<u64>().ok())
}

fn parse_accept_ranges(headers: &HeaderMap) -> bool {
    headers
        .get(ACCEPT_RANGES)
        .and_then(|v| v.to_str().ok())
        .map(|s| s.to_ascii_lowercase().contains("bytes"))
        .unwrap_or(false)
}

fn parse_content_type(headers: &HeaderMap) -> String {
    headers
        .get(CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("")
        .to_string()
}

async fn probe_range_support_async(
    client: &reqwest::Client,
    url: &str,
    headers: &[(String, String)],
) -> RangeProbeResult {
    let head_headers = build_header_map(headers, true);
    let mut head_ok_fallback: Option<RangeProbeResult> = None;

    if let Ok(resp) = client.head(url).headers(head_headers).send().await {
        let status = resp.status().as_u16();
        let final_url = resp.url().to_string();
        let resp_headers = resp.headers();
        let content_type = parse_content_type(resp_headers);
        let content_length = parse_content_length(resp_headers);
        let accept_ranges = parse_accept_ranges(resp_headers);

        if (200..300).contains(&status) {
            if accept_ranges && content_length.is_some() {
                return RangeProbeResult {
                    success: true,
                    status_code: status,
                    content_length,
                    accept_ranges: true,
                    content_type,
                    final_url,
                    error: None,
                };
            }
            head_ok_fallback = Some(RangeProbeResult {
                success: true,
                status_code: status,
                content_length,
                accept_ranges,
                content_type,
                final_url,
                error: None,
            });
        }
    }

    // Fallback to GET with Range: bytes=0-0
    let mut get_headers = build_header_map(headers, true);
    get_headers.insert(RANGE, HeaderValue::from_static("bytes=0-0"));

    match client.get(url).headers(get_headers).send().await {
        Ok(resp) => {
            let status = resp.status().as_u16();
            let final_url = resp.url().to_string();
            let resp_headers = resp.headers();
            let content_type = parse_content_type(resp_headers);

            if status == 206 {
                let total_from_range = resp_headers
                    .get(CONTENT_RANGE)
                    .and_then(|v| v.to_str().ok())
                    .and_then(parse_content_range_total);
                let content_length = total_from_range.or_else(|| {
                    head_ok_fallback.as_ref().and_then(|h| h.content_length)
                });
                RangeProbeResult {
                    success: true,
                    status_code: status,
                    content_length,
                    accept_ranges: true,
                    content_type,
                    final_url,
                    error: None,
                }
            } else if (200..300).contains(&status) {
                let content_length = parse_content_length(resp_headers)
                    .or_else(|| head_ok_fallback.as_ref().and_then(|h| h.content_length));
                let accept_ranges = parse_accept_ranges(resp_headers);
                RangeProbeResult {
                    success: true,
                    status_code: status,
                    content_length,
                    accept_ranges,
                    content_type,
                    final_url,
                    error: None,
                }
            } else if let Some(head_res) = head_ok_fallback {
                head_res
            } else {
                RangeProbeResult {
                    success: false,
                    status_code: status,
                    content_length: None,
                    accept_ranges: false,
                    content_type,
                    final_url,
                    error: Some(format!("HTTP {status}")),
                }
            }
        }
        Err(e) => {
            if let Some(head_res) = head_ok_fallback {
                head_res
            } else {
                RangeProbeResult {
                    success: false,
                    status_code: 0,
                    content_length: None,
                    accept_ranges: false,
                    content_type: String::new(),
                    final_url: url.to_string(),
                    error: Some(e.to_string()),
                }
            }
        }
    }
}

pub fn probe_range_support_impl(
    url: &str,
    headers: &[(String, String)],
    timeout_sec: f64,
) -> RangeProbeResult {
    let rt = match shared_runtime() {
        Ok(rt) => rt,
        Err(e) => {
            return RangeProbeResult {
                success: false,
                status_code: 0,
                content_length: None,
                accept_ranges: false,
                content_type: String::new(),
                final_url: url.to_string(),
                error: Some(e),
            }
        }
    };

    let timeout = Duration::from_secs_f64(timeout_sec.max(0.1));
    let client = match reqwest::Client::builder()
        .timeout(timeout)
        .redirect(reqwest::redirect::Policy::limited(10))
        .build()
    {
        Ok(c) => c,
        Err(e) => {
            return RangeProbeResult {
                success: false,
                status_code: 0,
                content_length: None,
                accept_ranges: false,
                content_type: String::new(),
                final_url: url.to_string(),
                error: Some(e.to_string()),
            }
        }
    };

    rt.block_on(probe_range_support_async(&client, url, headers))
}

async fn download_parallel_chunks(
    client: &reqwest::Client,
    url: &str,
    part_path: &Path,
    headers: &[(String, String)],
    total_len: u64,
    concurrency: usize,
    chunk_size: usize,
) -> Result<(u64, usize), String> {
    let file = File::create(part_path).map_err(|e| format!("Failed to create .part file: {e}"))?;
    file.set_len(total_len)
        .map_err(|e| format!("Failed to preallocate .part file: {e}"))?;
    let shared_file = Arc::new(Mutex::new(file));

    let mut ranges = Vec::new();
    let step = chunk_size as u64;
    let mut offset = 0u64;
    while offset < total_len {
        let end = (offset + step - 1).min(total_len - 1);
        ranges.push((offset, end));
        offset = end + 1;
    }
    let chunks_used = ranges.len();
    let sem = Arc::new(tokio::sync::Semaphore::new(concurrency.max(1)));
    let base_headers = Arc::new(headers.to_vec());

    let mut handles = Vec::with_capacity(chunks_used);
    for (start, end) in ranges {
        let client = client.clone();
        let sem = sem.clone();
        let file_arc = shared_file.clone();
        let target_url = url.to_string();
        let hdrs = base_headers.clone();

        handles.push(tokio::spawn(async move {
            let _permit = sem
                .acquire_owned()
                .await
                .map_err(|e| format!("Semaphore closed: {e}"))?;

            let mut req_headers = build_header_map(&hdrs, true);
            let range_val = format!("bytes={start}-{end}");
            req_headers.insert(
                RANGE,
                HeaderValue::from_str(&range_val).map_err(|e| e.to_string())?,
            );

            let resp = client
                .get(&target_url)
                .headers(req_headers)
                .send()
                .await
                .map_err(|e| format!("Chunk {start}-{end} request error: {e}"))?;

            let status = resp.status().as_u16();
            if status != 206 && status != 200 {
                return Err(format!("HTTP {status}"));
            }
            let ct = parse_content_type(resp.headers()).to_ascii_lowercase();
            if ct.contains("text/html") {
                return Err("Got HTML response — link likely expired".to_string());
            }

            let bytes = resp
                .bytes()
                .await
                .map_err(|e| format!("Chunk {start}-{end} read error: {e}"))?;

            let expected = (end - start + 1) as usize;
            if bytes.len() != expected {
                return Err(format!(
                    "Chunk {start}-{end} length mismatch: expected {expected}, got {}",
                    bytes.len()
                ));
            }

            let mut f = file_arc
                .lock()
                .map_err(|_| "File mutex poisoned".to_string())?;
            f.seek(SeekFrom::Start(start))
                .map_err(|e| format!("Seek error: {e}"))?;
            f.write_all(&bytes)
                .map_err(|e| format!("Write error: {e}"))?;
            Ok::<usize, String>(bytes.len())
        }));
    }

    let mut total_written = 0u64;
    for handle in handles {
        let written = handle
            .await
            .map_err(|e| format!("Chunk task join error: {e}"))??;
        total_written += written as u64;
    }

    {
        let mut f = shared_file
            .lock()
            .map_err(|_| "File mutex poisoned".to_string())?;
        f.flush().map_err(|e| format!("Flush error: {e}"))?;
    }

    Ok((total_written, chunks_used))
}

async fn download_streaming_fallback(
    client: &reqwest::Client,
    url: &str,
    part_path: &Path,
    headers: &[(String, String)],
) -> Result<(u64, usize), String> {
    let req_headers = build_header_map(headers, false);
    let mut resp = client
        .get(url)
        .headers(req_headers)
        .send()
        .await
        .map_err(|e| e.to_string())?;

    let status = resp.status().as_u16();
    if status != 200 && status != 206 {
        return Err(format!("HTTP {status}"));
    }

    let ct = parse_content_type(resp.headers()).to_ascii_lowercase();
    if ct.contains("text/html") {
        return Err("Got HTML response — link likely expired".to_string());
    }

    let file = File::create(part_path).map_err(|e| format!("Failed to create .part file: {e}"))?;
    let mut writer = BufWriter::new(file);
    let mut downloaded = 0u64;

    while let Some(chunk) = resp.chunk().await.map_err(|e| e.to_string())? {
        writer
            .write_all(&chunk)
            .map_err(|e| format!("Write error: {e}"))?;
        downloaded += chunk.len() as u64;
    }
    writer.flush().map_err(|e| format!("Flush error: {e}"))?;

    Ok((downloaded, 1))
}

pub fn download_file_parallel_impl(
    url: &str,
    output_path: &str,
    headers: &[(String, String)],
    concurrency: usize,
    chunk_size: usize,
    timeout_sec: f64,
    min_bytes: u64,
) -> DownloadResult {
    let fail = |err: String, size: u64, chunks: usize| DownloadResult {
        success: false,
        output_path: output_path.to_string(),
        size_bytes: size,
        chunks_used: chunks,
        error: Some(err),
    };

    let out = Path::new(output_path);
    if let Some(parent) = out.parent() {
        if !parent.as_os_str().is_empty() {
            if let Err(e) = fs::create_dir_all(parent) {
                return fail(format!("Failed to create output dir: {e}"), 0, 0);
            }
        }
    }

    let rt = match shared_runtime() {
        Ok(rt) => rt,
        Err(e) => return fail(e, 0, 0),
    };

    let timeout = Duration::from_secs_f64(timeout_sec.max(0.1));
    let client = match reqwest::Client::builder()
        .timeout(timeout)
        .redirect(reqwest::redirect::Policy::limited(10))
        .build()
    {
        Ok(c) => c,
        Err(e) => return fail(e.to_string(), 0, 0),
    };

    let part_path_str = format!("{output_path}.part");
    let part_path = Path::new(&part_path_str);

    let res = rt.block_on(async {
        let probe = probe_range_support_async(&client, url, headers).await;
        if probe.content_type.to_ascii_lowercase().contains("text/html") {
            return Err(("Got HTML response — link likely expired".to_string(), 0u64, 0usize));
        }
        if !probe.success && probe.status_code != 0 {
            let msg = probe
                .error
                .unwrap_or_else(|| format!("HTTP {}", probe.status_code));
            return Err((msg, 0, 0));
        }

        let effective_concurrency = concurrency.max(1);
        let use_parallel = probe.success
            && probe.accept_ranges
            && effective_concurrency > 1
            && chunk_size > 0
            && probe
                .content_length
                .map_or(false, |len| len >= 2 * chunk_size as u64);

        if use_parallel {
            let total_len = probe.content_length.unwrap();
            let target_url = if probe.final_url.is_empty() {
                url
            } else {
                &probe.final_url
            };
            download_parallel_chunks(
                &client,
                target_url,
                part_path,
                headers,
                total_len,
                effective_concurrency,
                chunk_size,
            )
            .await
            .map_err(|e| (e, 0, 0))
        } else {
            download_streaming_fallback(&client, url, part_path, headers)
                .await
                .map_err(|e| (e, 0, 0))
        }
    });

    let (downloaded, chunks_used) = match res {
        Ok(pair) => pair,
        Err((err, sz, ch)) => {
            let _ = fs::remove_file(part_path);
            return fail(err, sz, ch);
        }
    };

    if downloaded < min_bytes {
        let _ = fs::remove_file(part_path);
        return fail(
            format!("File too small ({downloaded} bytes) — likely broken"),
            downloaded,
            chunks_used,
        );
    }

    if out.exists() {
        let _ = fs::remove_file(out);
    }
    if let Err(e) = fs::rename(part_path, out) {
        let _ = fs::remove_file(part_path);
        return fail(format!("Failed to finalize file: {e}"), downloaded, chunks_used);
    }

    DownloadResult {
        success: true,
        output_path: output_path.to_string(),
        size_bytes: downloaded,
        chunks_used,
        error: None,
    }
}

fn time_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r"(\d+:)?(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d+:)?(\d{2}):(\d{2})[.,](\d{3})")
            .expect("valid time regex")
    })
}

fn block_split_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\n\s*\n").expect("valid block regex"))
}

fn html_tag_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"<[^>]+>").expect("valid tag regex"))
}

fn parse_timestamp_parts(h: Option<&str>, m: &str, s: &str, ms: &str) -> f64 {
    let hours: f64 = h
        .map(|v| v.trim_end_matches(':').parse::<f64>().unwrap_or(0.0))
        .unwrap_or(0.0);
    let mins: f64 = m.parse::<f64>().unwrap_or(0.0);
    let secs: f64 = s.parse::<f64>().unwrap_or(0.0);
    let millis: f64 = ms.parse::<f64>().unwrap_or(0.0);
    hours * 3600.0 + mins * 60.0 + secs + millis / 1000.0
}

/// Exact Rust equivalent of `stream_resolver.py:_parse_raw_subtitle_to_timestamped_text`.
pub fn parse_subtitle_lines_impl(raw_sub: &str, ext: &str) -> Vec<String> {
    let mut lines = Vec::new();
    let trimmed = raw_sub.trim();

    if ext == "json3" || trimmed.starts_with('{') {
        if let Ok(data) = serde_json::from_str::<serde_json::Value>(raw_sub) {
            if let Some(events) = data.get("events").and_then(|v| v.as_array()) {
                for ev in events {
                    let Some(segs) = ev.get("segs").and_then(|v| v.as_array()) else {
                        continue;
                    };
                    let mut combined = String::new();
                    for s in segs {
                        if let Some(u) = s.get("utf8").and_then(|v| v.as_str()) {
                            combined.push_str(u);
                        }
                    }
                    let txt = combined.replace('\n', " ");
                    let txt = txt.trim();
                    if txt.is_empty() {
                        continue;
                    }
                    let start_ms = ev
                        .get("tStartMs")
                        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
                        .unwrap_or(0);
                    let dur_ms = ev
                        .get("dDurationMs")
                        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
                        .unwrap_or(2000);
                    let s_sec = start_ms as f64 / 1000.0;
                    let e_sec = (start_ms + dur_ms) as f64 / 1000.0;
                    lines.push(format!("[{s_sec:.1}s - {e_sec:.1}s] {txt}"));
                }
                return lines;
            }
        }
    }

    // Fallback parse VTT / SRT
    let normalized = trimmed.replace("\r\n", "\n");
    let t_re = time_regex();
    let tag_re = html_tag_regex();

    for block in block_split_regex().split(&normalized) {
        let b_lines: Vec<&str> = block
            .lines()
            .map(|l| l.trim())
            .filter(|l| !l.is_empty())
            .collect();
        if b_lines.is_empty() {
            continue;
        }

        let mut matched_caps = None;
        let mut text_start_idx = 0usize;
        for (idx, line) in b_lines.iter().enumerate() {
            if let Some(caps) = t_re.captures(line) {
                matched_caps = Some(caps);
                text_start_idx = idx + 1;
                break;
            }
        }

        if let Some(caps) = matched_caps {
            if text_start_idx < b_lines.len() {
                let s_sec = parse_timestamp_parts(
                    caps.get(1).map(|m| m.as_str()),
                    caps.get(2).map(|m| m.as_str()).unwrap_or("0"),
                    caps.get(3).map(|m| m.as_str()).unwrap_or("0"),
                    caps.get(4).map(|m| m.as_str()).unwrap_or("0"),
                );
                let e_sec = parse_timestamp_parts(
                    caps.get(5).map(|m| m.as_str()),
                    caps.get(6).map(|m| m.as_str()).unwrap_or("0"),
                    caps.get(7).map(|m| m.as_str()).unwrap_or("0"),
                    caps.get(8).map(|m| m.as_str()).unwrap_or("0"),
                );
                let joined = b_lines[text_start_idx..].join(" ");
                let cleaned = tag_re.replace_all(&joined, "");
                let txt = cleaned.trim();
                if !txt.is_empty() {
                    lines.push(format!("[{s_sec:.1}s - {e_sec:.1}s] {txt}"));
                }
            }
        }
    }

    lines
}

#[cfg(feature = "python")]
fn video_link_to_pydict(py: Python<'_>, info: &VideoLinkInfo) -> PyResult<Py<PyDict>> {
    let d = PyDict::new_bound(py);
    d.set_item("raw_url", &info.raw_url)?;
    d.set_item("content_hash", &info.content_hash)?;
    d.set_item("bitrate", info.bitrate)?;
    d.set_item("post_time", &info.post_time)?;
    d.set_item("unix_ts", info.unix_ts)?;
    d.set_item("filename", &info.filename)?;
    Ok(d.unbind())
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (url, fallback_unix_ts=None))]
pub fn parse_douyin_url(
    py: Python<'_>,
    url: &str,
    fallback_unix_ts: Option<i64>,
) -> PyResult<Option<Py<PyDict>>> {
    match parse_douyin_url_impl(url, fallback_unix_ts) {
        Some(info) => Ok(Some(video_link_to_pydict(py, &info)?)),
        None => Ok(None),
    }
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn deduplicate_urls(
    py: Python<'_>,
    urls: Vec<String>,
) -> PyResult<(Vec<Py<PyDict>>, Py<PyDict>)> {
    let (unique, report) = deduplicate_urls_impl(&urls);

    let mut py_unique = Vec::with_capacity(unique.len());
    for u in &unique {
        py_unique.push(video_link_to_pydict(py, u)?);
    }

    let dup_list = PyList::empty_bound(py);
    for d in &report.duplicates {
        let dd = PyDict::new_bound(py);
        dd.set_item("kept", &d.kept)?;
        dd.set_item("removed", &d.removed)?;
        dd.set_item("reason", &d.reason)?;
        dup_list.append(dd)?;
    }

    let py_report = PyDict::new_bound(py);
    py_report.set_item("total_raw", report.total_raw)?;
    py_report.set_item("skipped_parse", report.skipped_parse)?;
    py_report.set_item("duplicates_removed", report.duplicates_removed)?;
    py_report.set_item("unique_to_download", report.unique_to_download)?;
    py_report.set_item("duplicates", dup_list)?;

    Ok((py_unique, py_report.unbind()))
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (url, headers=None, timeout_sec=10.0))]
pub fn probe_range_support(
    py: Python<'_>,
    url: &str,
    headers: Option<HashMap<String, String>>,
    timeout_sec: f64,
) -> PyResult<Py<PyDict>> {
    let hdr_vec: Vec<(String, String)> = headers
        .unwrap_or_default()
        .into_iter()
        .collect();
    let res = py.allow_threads(|| probe_range_support_impl(url, &hdr_vec, timeout_sec));

    let d = PyDict::new_bound(py);
    d.set_item("success", res.success)?;
    d.set_item("status_code", res.status_code)?;
    d.set_item("content_length", res.content_length)?;
    d.set_item("accept_ranges", res.accept_ranges)?;
    d.set_item("content_type", res.content_type)?;
    d.set_item("final_url", res.final_url)?;
    d.set_item("error", res.error)?;
    Ok(d.unbind())
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (url, output_path, headers=None, concurrency=4, chunk_size=1048576, timeout_sec=30.0, min_bytes=10000))]
pub fn download_file_parallel(
    py: Python<'_>,
    url: &str,
    output_path: &str,
    headers: Option<HashMap<String, String>>,
    concurrency: usize,
    chunk_size: usize,
    timeout_sec: f64,
    min_bytes: u64,
) -> PyResult<Py<PyDict>> {
    let hdr_vec: Vec<(String, String)> = headers
        .unwrap_or_default()
        .into_iter()
        .collect();
    let res = py.allow_threads(|| {
        download_file_parallel_impl(
            url,
            output_path,
            &hdr_vec,
            concurrency,
            chunk_size,
            timeout_sec,
            min_bytes,
        )
    });

    let d = PyDict::new_bound(py);
    d.set_item("success", res.success)?;
    d.set_item("output_path", res.output_path)?;
    d.set_item("size_bytes", res.size_bytes)?;
    d.set_item("chunks_used", res.chunks_used)?;
    d.set_item("error", res.error)?;
    Ok(d.unbind())
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn parse_subtitle_to_timestamped_lines(raw_sub: &str, ext: &str) -> Vec<String> {
    parse_subtitle_lines_impl(raw_sub, ext)
}
