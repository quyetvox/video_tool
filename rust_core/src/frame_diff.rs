#[cfg(feature = "python")]
use numpy::{PyReadonlyArray2, PyUntypedArrayMethods};
#[cfg(feature = "python")]
use pyo3::exceptions::PyValueError;
#[cfg(feature = "python")]
use pyo3::prelude::*;
#[cfg(feature = "python")]
use pyo3::types::PyList;

#[inline]
fn round_ties_even_3(val: f64) -> f64 {
    let r = (val * 1000.0).round_ties_even() / 1000.0;
    if r == 0.0 {
        0.0
    } else {
        r
    }
}

/// Pure-Rust MAE frame difference between two grayscale u8 buffers:
/// `mean(|curr[i] as f32 - prev[i] as f32|)`.
pub fn frame_diff_mae_impl(curr: &[u8], prev: &[u8]) -> Result<f64, String> {
    if curr.len() != prev.len() {
        return Err(format!(
            "Frame buffer lengths do not match: {} vs {}",
            curr.len(),
            prev.len()
        ));
    }
    if curr.is_empty() {
        return Err("Frame buffers must not be empty".to_string());
    }

    let sum: u64 = curr
        .iter()
        .zip(prev.iter())
        .map(|(&c, &p)| c.abs_diff(p) as u64)
        .sum();

    Ok(sum as f64 / curr.len() as f64)
}

/// Accumulates pairwise `|frame[t] - frame[t-1]|` across columns into a `height`-length
/// row-activity vector, matching `s03_subtitle_detect.py:211-236`.
pub fn accumulate_row_activity_impl(
    frames: &[&[u8]],
    width: usize,
    height: usize,
) -> Result<Vec<f64>, String> {
    if width == 0 || height == 0 {
        return Err(format!("Invalid frame dimensions: {width}x{height}"));
    }
    let expected_len = width
        .checked_mul(height)
        .ok_or_else(|| "Frame dimensions overflow usize".to_string())?;

    for (idx, frame) in frames.iter().enumerate() {
        if frame.len() != expected_len {
            return Err(format!(
                "Frame {idx} length {} does not match expected {} ({width}x{height})",
                frame.len(),
                expected_len
            ));
        }
    }

    let mut row_activity = vec![0.0_f64; height];
    if frames.len() < 2 {
        return Ok(row_activity);
    }

    for pair in frames.windows(2) {
        let prev = pair[0];
        let curr = pair[1];
        for y in 0..height {
            let start = y * width;
            let end = start + width;
            let row_sum: u64 = curr[start..end]
                .iter()
                .zip(prev[start..end].iter())
                .map(|(&c, &p)| c.abs_diff(p) as u64)
                .sum();
            row_activity[y] += row_sum as f64;
        }
    }

    Ok(row_activity)
}

fn find_clusters(active_rows: &[usize], gap_tolerance: usize) -> Vec<(usize, usize)> {
    if active_rows.is_empty() {
        return Vec::new();
    }
    let mut clusters = Vec::new();
    let mut start = active_rows[0];
    let mut prev = active_rows[0];

    for &row in &active_rows[1..] {
        if row.saturating_sub(prev) > gap_tolerance {
            clusters.push((start, prev));
            start = row;
        }
        prev = row;
    }
    clusters.push((start, prev));
    clusters
}

/// Detects the dominant burn-in subtitle band `[ymin, xmin, ymax, xmax]` from per-row activity,
/// matching `s03_subtitle_detect.py:238-307`.
pub fn detect_subtitle_band_impl(
    row_activity: &[f64],
    video_h: usize,
    padding_y: f64,
) -> Option<[f64; 4]> {
    if row_activity.is_empty() || video_h == 0 {
        return None;
    }

    let n = row_activity.len() as f64;
    let mean = row_activity.iter().sum::<f64>() / n;
    let variance = row_activity
        .iter()
        .map(|&x| {
            let d = x - mean;
            d * d
        })
        .sum::<f64>()
        / n;
    let std = variance.sqrt();
    let threshold = mean + 1.2 * std;

    let active_rows: Vec<usize> = row_activity
        .iter()
        .enumerate()
        .filter_map(|(idx, &val)| if val > threshold { Some(idx) } else { None })
        .collect();

    if active_rows.is_empty() {
        return None;
    }

    let top_zone_max = (video_h as f64 * 0.30) as usize;
    let bot_zone_min = (video_h as f64 * 0.50) as usize;

    let filtered_top: Vec<usize> = active_rows
        .iter()
        .copied()
        .filter(|&r| r <= top_zone_max)
        .collect();
    let filtered_bot: Vec<usize> = active_rows
        .iter()
        .copied()
        .filter(|&r| r >= bot_zone_min)
        .collect();

    let clusters_top = find_clusters(&filtered_top, 5);
    let clusters_bot = find_clusters(&filtered_bot, 5);

    if clusters_top.is_empty() && clusters_bot.is_empty() {
        return None;
    }

    let min_h_px = 10usize.max((video_h as f64 * 0.03) as usize);
    let max_h_px = (video_h as f64 * 0.18) as usize;

    let score_cluster = |(c_top, c_bot): (usize, usize)| -> f64 {
        let cluster_h = c_bot.saturating_sub(c_top);
        if cluster_h < min_h_px || cluster_h > max_h_px {
            return -1.0;
        }
        let end = (c_bot + 1).min(row_activity.len());
        let total_act: f64 = row_activity[c_top..end].iter().sum();
        total_act / cluster_h.max(1) as f64
    };

    let get_best_cluster = |clusters: &[(usize, usize)]| -> Option<(usize, usize)> {
        let mut best: Option<(f64, (usize, usize))> = None;
        for &c in clusters {
            let s = score_cluster(c);
            if s > 0.0 {
                match best {
                    None => best = Some((s, c)),
                    Some((bs, _)) if s > bs => best = Some((s, c)),
                    _ => {}
                }
            }
        }
        best.map(|(_, c)| c)
    };

    let best_bot = get_best_cluster(&clusters_bot);
    let best_top = get_best_cluster(&clusters_top);

    let best_cluster = if let Some(c) = best_bot {
        c
    } else if let Some(c) = best_top {
        c
    } else {
        *clusters_top
            .iter()
            .chain(clusters_bot.iter())
            .max_by_key(|&&(c_top, c_bot)| c_bot.saturating_sub(c_top))?
    };

    let (cluster_top_px, cluster_bottom_px) = best_cluster;
    let pad_px = 3usize.max((video_h as f64 * padding_y) as usize);

    let top_px = cluster_top_px.saturating_sub(pad_px);
    let bottom_px = video_h.min(cluster_bottom_px.saturating_add(pad_px));

    Some([
        round_ties_even_3(top_px as f64 / video_h as f64),
        0.05,
        round_ties_even_3(bottom_px as f64 / video_h as f64),
        0.95,
    ])
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn compute_frame_diff_mae(
    curr_gray: &[u8],
    prev_gray: &[u8],
    width: usize,
    height: usize,
) -> PyResult<f64> {
    let expected = width
        .checked_mul(height)
        .ok_or_else(|| PyValueError::new_err("Frame dimensions overflow"))?;
    if curr_gray.len() != expected || prev_gray.len() != expected {
        return Err(PyValueError::new_err(format!(
            "Expected buffer length {expected} ({width}x{height}), got {} and {}",
            curr_gray.len(),
            prev_gray.len()
        )));
    }
    frame_diff_mae_impl(curr_gray, prev_gray).map_err(PyValueError::new_err)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn compute_frame_diff_mae_array(
    curr_gray: PyReadonlyArray2<'_, u8>,
    prev_gray: PyReadonlyArray2<'_, u8>,
) -> PyResult<f64> {
    if curr_gray.shape() != prev_gray.shape() {
        return Err(PyValueError::new_err(format!(
            "Array shapes do not match: {:?} vs {:?}",
            curr_gray.shape(),
            prev_gray.shape()
        )));
    }
    if curr_gray.shape().contains(&0) {
        return Err(PyValueError::new_err("Input arrays must not be empty"));
    }

    if let (Ok(c), Ok(p)) = (curr_gray.as_slice(), prev_gray.as_slice()) {
        return frame_diff_mae_impl(c, p).map_err(PyValueError::new_err);
    }

    let c_vec: Vec<u8> = curr_gray.as_array().iter().copied().collect();
    let p_vec: Vec<u8> = prev_gray.as_array().iter().copied().collect();
    frame_diff_mae_impl(&c_vec, &p_vec).map_err(PyValueError::new_err)
}

#[cfg(feature = "python")]
#[pyfunction]
pub fn accumulate_row_activity(
    frames_gray: Bound<'_, PyList>,
    width: usize,
    height: usize,
) -> PyResult<Vec<f64>> {
    let mut owned_frames: Vec<Vec<u8>> = Vec::with_capacity(frames_gray.len());
    for item in frames_gray.iter() {
        if let Ok(bytes) = item.extract::<&[u8]>() {
            owned_frames.push(bytes.to_vec());
        } else if let Ok(arr) = item.extract::<PyReadonlyArray2<'_, u8>>() {
            if let Ok(s) = arr.as_slice() {
                owned_frames.push(s.to_vec());
            } else {
                owned_frames.push(arr.as_array().iter().copied().collect());
            }
        } else {
            return Err(PyValueError::new_err(
                "Each frame must be bytes/bytearray or a 2D uint8 numpy ndarray",
            ));
        }
    }

    let refs: Vec<&[u8]> = owned_frames.iter().map(|v| v.as_slice()).collect();
    accumulate_row_activity_impl(&refs, width, height).map_err(PyValueError::new_err)
}

#[cfg(feature = "python")]
#[pyfunction]
#[pyo3(signature = (row_activity, video_h, padding_y=0.02))]
pub fn detect_subtitle_band(
    row_activity: Vec<f64>,
    video_h: usize,
    padding_y: f64,
) -> Option<[f64; 4]> {
    detect_subtitle_band_impl(&row_activity, video_h, padding_y)
}
