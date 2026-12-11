use std::fs::File;
use std::io::Read;
use std::path::Path;

#[cfg(feature = "python")]
use pyo3::prelude::*;
#[cfg(feature = "python")]
use pyo3::types::{PyDict, PyList};

#[derive(Debug, Clone, PartialEq)]
pub struct VadSegment {
    pub start: f64,
    pub end: f64,
}

#[inline]
fn round_ties_even_n(val: f64, decimals: i32) -> f64 {
    let factor = 10_f64.powi(decimals);
    let r = (val * factor).round_ties_even() / factor;
    if r == 0.0 {
        0.0
    } else {
        r
    }
}

#[inline]
fn rms_of_slice(slice: &[f32]) -> f64 {
    if slice.is_empty() {
        return (1e-12_f64).sqrt();
    }
    let mut sum_sq = 0.0_f64;
    for &x in slice {
        let v = x as f64;
        sum_sq += v * v;
    }
    ((sum_sq / slice.len() as f64) + 1e-12).sqrt()
}

fn percentile(values: &[f64], p: f64) -> f64 {
    if values.is_empty() {
        return 0.0;
    }
    let mut sorted = values.to_vec();
    sorted.sort_by(|a, b| a.total_cmp(b));
    let n = sorted.len();
    if n == 1 {
        return sorted[0];
    }
    let idx = (p / 100.0) * (n - 1) as f64;
    let lo = idx.floor() as usize;
    let hi = idx.ceil() as usize;
    if lo == hi {
        sorted[lo]
    } else {
        let frac = idx - lo as f64;
        sorted[lo] + frac * (sorted[hi] - sorted[lo])
    }
}

/// Reads a 16-bit or 32-bit PCM WAV file and returns mono normalized f32 samples in [-1.0, 1.0] and sample rate.
pub fn read_wav_mono_f32(path: &Path) -> Result<(Vec<f32>, u32), String> {
    let mut file = File::open(path).map_err(|e| format!("Failed to open WAV: {e}"))?;
    let mut data = Vec::new();
    file.read_to_end(&mut data)
        .map_err(|e| format!("Failed to read WAV: {e}"))?;

    if data.len() < 12 || &data[0..4] != b"RIFF" || &data[8..12] != b"WAVE" {
        return Err("Not a valid RIFF/WAVE file".to_string());
    }

    let mut pos = 12usize;
    let mut sample_rate = 0u32;
    let mut n_channels = 0u16;
    let mut bits_per_sample = 0u16;
    let mut audio_format = 0u16;
    let mut is_extensible_pcm = false;
    let mut pcm_bytes: Option<&[u8]> = None;

    while pos + 8 <= data.len() {
        let chunk_id = &data[pos..pos + 4];
        let chunk_size =
            u32::from_le_bytes([data[pos + 4], data[pos + 5], data[pos + 6], data[pos + 7]])
                as usize;
        pos += 8;

        let available = data.len().saturating_sub(pos);
        let read_len = chunk_size.min(available);

        if chunk_id == b"fmt " {
            if read_len < 16 {
                return Err("Invalid fmt chunk".to_string());
            }
            audio_format = u16::from_le_bytes([data[pos], data[pos + 1]]);
            n_channels = u16::from_le_bytes([data[pos + 2], data[pos + 3]]);
            sample_rate =
                u32::from_le_bytes([data[pos + 4], data[pos + 5], data[pos + 6], data[pos + 7]]);
            bits_per_sample = u16::from_le_bytes([data[pos + 14], data[pos + 15]]);
            if audio_format == 0xFFFE && read_len >= 40 {
                // WAVE_FORMAT_EXTENSIBLE SubFormat GUID first two bytes == 1 (PCM)
                let sub_fmt = u16::from_le_bytes([data[pos + 24], data[pos + 25]]);
                is_extensible_pcm = sub_fmt == 1;
            }
        } else if chunk_id == b"data" {
            pcm_bytes = Some(&data[pos..pos + read_len]);
            break;
        }

        let padded = chunk_size + (chunk_size % 2);
        pos = pos.saturating_add(padded);
    }

    let raw = pcm_bytes.ok_or_else(|| "No data chunk in WAV".to_string())?;
    if sample_rate == 0 || n_channels == 0 {
        return Err("Missing fmt chunk metadata".to_string());
    }
    if audio_format != 1 && !(audio_format == 0xFFFE && is_extensible_pcm) {
        return Err(format!("Unsupported WAV audio format: {audio_format}"));
    }

    let ch = n_channels as usize;
    let samples: Vec<f32> = match bits_per_sample {
        16 => {
            if ch == 1 {
                raw.chunks_exact(2)
                    .map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32768.0)
                    .collect()
            } else {
                let frame_bytes = ch * 2;
                raw.chunks_exact(frame_bytes)
                    .map(|frame| {
                        let mut sum = 0.0_f32;
                        for c in 0..ch {
                            let off = c * 2;
                            sum += i16::from_le_bytes([frame[off], frame[off + 1]]) as f32 / 32768.0;
                        }
                        sum / ch as f32
                    })
                    .collect()
            }
        }
        32 => {
            if ch == 1 {
                raw.chunks_exact(4)
                    .map(|b| i32::from_le_bytes([b[0], b[1], b[2], b[3]]) as f32 / 2147483648.0)
                    .collect()
            } else {
                let frame_bytes = ch * 4;
                raw.chunks_exact(frame_bytes)
                    .map(|frame| {
                        let mut sum = 0.0_f32;
                        for c in 0..ch {
                            let off = c * 4;
                            sum += i32::from_le_bytes([
                                frame[off],
                                frame[off + 1],
                                frame[off + 2],
                                frame[off + 3],
                            ]) as f32
                                / 2147483648.0;
                        }
                        sum / ch as f32
                    })
                    .collect()
            }
        }
        other => return Err(format!("Unsupported sample width: {other} bits")),
    };

    Ok((samples, sample_rate))
}

/// Pure-Rust implementation of `AudioVAD.refine_timestamps`.
pub fn refine_timestamps_samples(
    samples: &[f32],
    sample_rate: u32,
    segments: &[VadSegment],
) -> Vec<VadSegment> {
    if segments.is_empty() || sample_rate == 0 {
        return segments.to_vec();
    }

    let sr = sample_rate as f64;
    let total_duration = samples.len() as f64 / sr;
    let frame_len = (sr * 0.020) as usize;

    if frame_len == 0 || samples.len() < frame_len {
        return segments.to_vec();
    }

    let hop_step = 1.max(samples.len() / (frame_len * 500));
    let step = frame_len * hop_step;
    let mut frame_energies = Vec::new();
    let mut i = 0usize;
    while i < samples.len() - frame_len {
        frame_energies.push(rms_of_slice(&samples[i..i + frame_len]));
        i += step;
    }

    let global_noise_floor = if frame_energies.is_empty() {
        0.001
    } else {
        percentile(&frame_energies, 15.0)
    };
    let speech_threshold = (global_noise_floor * 3.5).max(0.005);
    let half_frame = (frame_len / 2).max(1);

    let mut refined = Vec::with_capacity(segments.len());
    let mut prev_end = 0.0_f64;

    for seg in segments {
        let mut s_time = seg.start;
        let mut e_time = seg.end;
        let orig_s = s_time;
        let orig_e = e_time;

        let search_s_time = (prev_end + 0.05).max(s_time - 0.8);
        let start_sample = ((search_s_time * sr) as isize).max(0) as usize;
        let end_sample = samples
            .len()
            .min(((total_duration.min(s_time + 3.0) * sr).max(0.0)) as usize);

        if start_sample < end_sample && (end_sample - start_sample) >= frame_len {
            let mut idx = start_sample;
            let limit = end_sample - frame_len;
            while idx < limit {
                let rms = rms_of_slice(&samples[idx..idx + frame_len]);
                if rms >= speech_threshold {
                    let detected_sec = idx as f64 / sr;
                    if detected_sec < s_time - 0.05 {
                        s_time = search_s_time.max(detected_sec - 0.05);
                    } else if detected_sec > s_time + 0.15 {
                        s_time = orig_s.max(detected_sec - 0.05);
                    }
                    break;
                }
                idx += half_frame;
            }
        }

        let tail_start_sample = (((s_time + 0.2).max(e_time - 2.5) * sr).max(0.0)) as usize;
        let tail_end_sample = samples
            .len()
            .min(((total_duration.min(e_time + 0.5) * sr).max(0.0)) as usize);

        if tail_start_sample < tail_end_sample && (tail_end_sample - tail_start_sample) >= frame_len
        {
            let mut idx = tail_end_sample - frame_len;
            while idx > tail_start_sample {
                let rms = rms_of_slice(&samples[idx..idx + frame_len]);
                if rms >= speech_threshold {
                    let detected_offset = (idx + frame_len) as f64 / sr;
                    if e_time - detected_offset >= 0.3 {
                        e_time = orig_e.min((s_time + 0.3).max(detected_offset + 0.08));
                    }
                    break;
                }
                if idx <= tail_start_sample + half_frame {
                    break;
                }
                idx -= half_frame;
            }
        }

        let out_s = round_ties_even_n(s_time, 3);
        let out_e = round_ties_even_n(e_time.max(s_time + 0.2), 3);
        prev_end = out_e;
        refined.push(VadSegment {
            start: out_s,
            end: out_e,
        });
    }

    refined
}

/// Pure-Rust implementation of `AudioVAD.find_peak_voice_window`.
pub fn find_peak_voice_window_samples(
    samples: &[f32],
    sample_rate: u32,
    window_sec: f64,
    hop_sec: f64,
) -> (f64, f64, f64) {
    if samples.is_empty() || sample_rate == 0 {
        return (0.0, window_sec, -100.0);
    }

    let sr = sample_rate as f64;
    let total_dur = samples.len() as f64 / sr;
    if total_dur <= window_sec {
        let rms = rms_of_slice(samples);
        let rms_db = 20.0 * (rms + 1e-9).log10();
        return (0.0, total_dur, rms_db);
    }

    let win_len = (window_sec * sr) as usize;
    let hop_len = 1.max((hop_sec * sr) as usize);
    if win_len == 0 || samples.len() <= win_len {
        return (0.0, total_dur, -100.0);
    }

    let mut best_rms = -100.0_f64;
    let mut best_start = 0.0_f64;

    let limit = samples.len() - win_len;
    let mut i = 0usize;
    while i < limit {
        let rms = rms_of_slice(&samples[i..i + win_len]);
        let rms_db = 20.0 * (rms + 1e-9).log10();
        if rms_db > best_rms {
            best_rms = rms_db;
            best_start = i as f64 / sr;
        }
        i += hop_len;
    }

    (
        round_ties_even_n(best_start, 2),
        round_ties_even_n(best_start + window_sec, 2),
        round_ties_even_n(best_rms, 1),
    )
}

/// Pure-Rust implementation of `SmartSplitter.detect_voice_vad_pause` on 16-bit LE mono PCM bytes.
pub fn detect_voice_vad_pause_pcm_impl(
    pcm_s16le: &[u8],
    sample_rate: u32,
    start_sec: f64,
    target_sec: f64,
) -> Option<f64> {
    if pcm_s16le.len() < 3200 || sample_rate == 0 {
        return None;
    }

    let samples: Vec<f32> = pcm_s16le
        .chunks_exact(2)
        .map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32768.0)
        .collect();

    let sr = sample_rate as f64;
    let window_size = (sr * 0.05) as usize;
    let hop_size = (sr * 0.025) as usize;
    if window_size == 0 || hop_size == 0 || samples.len() <= window_size {
        return None;
    }

    let mut rms_list = Vec::new();
    let mut timestamps = Vec::new();
    let limit = samples.len() - window_size;
    let mut i = 0usize;
    while i < limit {
        let rms = rms_of_slice(&samples[i..i + window_size]);
        rms_list.push(rms);
        timestamps.push(start_sec + (i as f64 + window_size as f64 / 2.0) / sr);
        i += hop_size;
    }

    if rms_list.is_empty() {
        return None;
    }

    let bg_energy = percentile(&rms_list, 20.0);
    let speech_threshold = bg_energy * 1.6 + 0.003;

    let mut valleys: Vec<(f64, f64, f64)> = Vec::new();
    let mut in_valley = false;
    let mut v_start = 0.0_f64;

    for (&t, &rms) in timestamps.iter().zip(rms_list.iter()) {
        if rms <= speech_threshold {
            if !in_valley {
                in_valley = true;
                v_start = t;
            }
        } else if in_valley {
            in_valley = false;
            let v_dur = t - v_start;
            if v_dur >= 0.25 {
                valleys.push((v_start, t, v_dur));
            }
        }
    }
    if in_valley {
        if let Some(&last_t) = timestamps.last() {
            let v_dur = last_t - v_start;
            if v_dur >= 0.25 {
                valleys.push((v_start, last_t, v_dur));
            }
        }
    }

    if !valleys.is_empty() {
        let best = valleys
            .iter()
            .max_by(|a, b| {
                let score_a = a.2 * 2.0 - (((a.0 + a.1) / 2.0) - target_sec).abs() * 0.08;
                let score_b = b.2 * 2.0 - (((b.0 + b.1) / 2.0) - target_sec).abs() * 0.08;
                score_a.total_cmp(&score_b)
            })
            .unwrap();
        return Some((best.0 + best.1) / 2.0);
    }

    let mut best_fallback: Option<(f64, f64)> = None;
    for (&t, &r) in timestamps.iter().zip(rms_list.iter()) {
        if (t - target_sec).abs() <= 15.0 {
            match best_fallback {
                None => best_fallback = Some((t, r)),
                Some((_, best_r)) if r < best_r => best_fallback = Some((t, r)),
                _ => {}
            }
        }
    }
    best_fallback.map(|(t, _)| t)
}

#[cfg(feature = "python")]
fn extract_f64_or_default(dict: &Bound<'_, PyDict>, key: &str, default: f64) -> f64 {
    match dict.get_item(key) {
        Ok(Some(val)) if !val.is_none() => {
            if let Ok(v) = val.extract::<f64>() {
                v
            } else if let Ok(s) = val.extract::<String>() {
                s.trim().parse::<f64>().unwrap_or(default)
            } else {
                default
            }
        }
        _ => default,
    }
}

#[cfg(feature = "python")]
fn copy_py_segments(segments: &Bound<'_, PyList>) -> PyResult<Vec<Py<PyDict>>> {
    let mut out = Vec::with_capacity(segments.len());
    for item in segments.iter() {
        let dict = item.downcast::<PyDict>()?;
        out.push(dict.copy()?.unbind());
    }
    Ok(out)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn refine_timestamps(
    py: Python<'_>,
    wav_path: &str,
    segments: Bound<'_, PyList>,
) -> PyResult<Vec<Py<PyDict>>> {
    if segments.is_empty() {
        return Ok(Vec::new());
    }
    let path = Path::new(wav_path);
    if !path.exists() {
        return copy_py_segments(&segments);
    }

    let (samples, sr) = match read_wav_mono_f32(path) {
        Ok(res) => res,
        Err(_) => return copy_py_segments(&segments),
    };

    let mut vad_segs = Vec::with_capacity(segments.len());
    let mut dict_copies = Vec::with_capacity(segments.len());
    for item in segments.iter() {
        let dict = item.downcast::<PyDict>()?;
        let s = extract_f64_or_default(dict, "start", 0.0);
        let e = extract_f64_or_default(dict, "end", s + 1.0);
        vad_segs.push(VadSegment { start: s, end: e });
        dict_copies.push(dict.copy()?);
    }

    let refined = refine_timestamps_samples(&samples, sr, &vad_segs);
    let mut out = Vec::with_capacity(dict_copies.len());
    for (dict, r) in dict_copies.into_iter().zip(refined.into_iter()) {
        dict.set_item("start", r.start)?;
        dict.set_item("end", r.end)?;
        out.push(dict.unbind());
    }
    let _ = py;
    Ok(out)
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (wav_path, window_sec=15.0, hop_sec=2.0))]
pub fn find_peak_voice_window(
    wav_path: &str,
    window_sec: f64,
    hop_sec: f64,
) -> PyResult<(f64, f64, f64)> {
    let path = Path::new(wav_path);
    if !path.exists() {
        return Ok((0.0, window_sec, -100.0));
    }
    match read_wav_mono_f32(path) {
        Ok((samples, sr)) => Ok(find_peak_voice_window_samples(
            &samples, sr, window_sec, hop_sec,
        )),
        Err(_) => Ok((0.0, window_sec, -100.0)),
    }
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn detect_voice_vad_pause_pcm(
    pcm_s16le: &[u8],
    sample_rate: u32,
    start_sec: f64,
    target_sec: f64,
) -> Option<f64> {
    detect_voice_vad_pause_pcm_impl(pcm_s16le, sample_rate, start_sec, target_sec)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn make_wav_bytes(sr: u32, channels: u16, samples: &[i16]) -> Vec<u8> {
        let data_bytes = (samples.len() * 2) as u32;
        let byte_rate = sr * (channels as u32) * 2;
        let block_align = channels * 2;
        let mut buf = Vec::with_capacity(44 + data_bytes as usize);
        buf.extend_from_slice(b"RIFF");
        buf.extend_from_slice(&(36 + data_bytes).to_le_bytes());
        buf.extend_from_slice(b"WAVE");
        buf.extend_from_slice(b"fmt ");
        buf.extend_from_slice(&16u32.to_le_bytes());
        buf.extend_from_slice(&1u16.to_le_bytes()); // PCM
        buf.extend_from_slice(&channels.to_le_bytes());
        buf.extend_from_slice(&sr.to_le_bytes());
        buf.extend_from_slice(&byte_rate.to_le_bytes());
        buf.extend_from_slice(&block_align.to_le_bytes());
        buf.extend_from_slice(&16u16.to_le_bytes());
        buf.extend_from_slice(b"data");
        buf.extend_from_slice(&data_bytes.to_le_bytes());
        for &s in samples {
            buf.extend_from_slice(&s.to_le_bytes());
        }
        buf
    }

    #[test]
    fn test_read_wav_stereo_16bit() {
        let tmp_dir = std::env::temp_dir();
        let wav_path = tmp_dir.join("sub_video_test_stereo.wav");
        // 4 frames stereo: (16384, 0), (-16384, 16384), ...
        let pcm = vec![16384i16, 0, -16384, 16384, 8192, 8192, 0, 0];
        let wav = make_wav_bytes(16000, 2, &pcm);
        {
            let mut f = File::create(&wav_path).unwrap();
            f.write_all(&wav).unwrap();
        }
        let (samples, sr) = read_wav_mono_f32(&wav_path).unwrap();
        let _ = std::fs::remove_file(&wav_path);

        assert_eq!(sr, 16000);
        assert_eq!(samples.len(), 4);
        assert!((samples[0] - 0.25).abs() < 1e-5);
        assert!((samples[1] - 0.0).abs() < 1e-5);
        assert!((samples[2] - 0.25).abs() < 1e-5);
        assert!((samples[3] - 0.0).abs() < 1e-5);
    }

    #[test]
    fn test_refine_timestamps_snaps_onset_and_offset() {
        let sr = 16000u32;
        // 5 seconds total:
        // [0.0..1.2s]: silence (low noise)
        // [1.2..2.2s]: loud speech (0.5 amplitude)
        // [2.2..5.0s]: silence
        let mut samples = vec![0.0005_f32; (5 * sr) as usize];
        for i in (1.2 * sr as f64) as usize..(2.2 * sr as f64) as usize {
            samples[i] = if i % 2 == 0 { 0.5 } else { -0.5 };
        }
        // Segment reported as [1.5, 3.0] -> onset is 0.3s earlier (1.2s), offset is 0.8s earlier (2.2s)
        let input = vec![VadSegment {
            start: 1.5,
            end: 3.0,
        }];
        let out = refine_timestamps_samples(&samples, sr, &input);
        assert_eq!(out.len(), 1);
        // Should snap start near 1.2 - 0.05 = 1.15
        assert!((out[0].start - 1.15).abs() <= 0.015, "start={}", out[0].start);
        // Should snap end near 2.2 + 0.08 = 2.28
        assert!((out[0].end - 2.28).abs() <= 0.015, "end={}", out[0].end);
    }

    #[test]
    fn test_find_peak_voice_window() {
        let sr = 1000u32;
        let mut samples = vec![0.01_f32; (30 * sr) as usize];
        // Make [10s..25s] loud
        for i in (10 * sr) as usize..(25 * sr) as usize {
            samples[i] = 0.5;
        }
        let (s, e, db) = find_peak_voice_window_samples(&samples, sr, 15.0, 2.0);
        assert_eq!(s, 10.0);
        assert_eq!(e, 25.0);
        assert!(db > -7.0 && db < -5.5, "db={db}");
    }

    #[test]
    fn test_detect_voice_vad_pause_pcm() {
        let sr = 16000u32;
        // 4 seconds at 16kHz: speech [0..1.5], pause [1.5..2.3], speech [2.3..4.0]
        let n_samples = (4 * sr) as usize;
        let mut pcm_bytes = Vec::with_capacity(n_samples * 2);
        for i in 0..n_samples {
            let t = i as f64 / sr as f64;
            let amp: i16 = if (1.5..2.3).contains(&t) {
                20
            } else if i % 2 == 0 {
                10000
            } else {
                -10000
            };
            pcm_bytes.extend_from_slice(&amp.to_le_bytes());
        }
        let pause = detect_voice_vad_pause_pcm_impl(&pcm_bytes, sr, 10.0, 12.0).unwrap();
        // Midpoint of [1.5, 2.3] relative to start_sec=10.0 is ~11.9
        assert!((pause - 11.9).abs() < 0.1, "pause={pause}");
    }
}
