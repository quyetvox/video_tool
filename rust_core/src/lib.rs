pub mod frame_diff;
pub mod range_dl;
pub mod subtitle;
pub mod vad;

#[cfg(feature = "python")]
use pyo3::prelude::*;

#[cfg(feature = "python")]
#[pymodule]
fn sub_video_rust(m: &Bound<'_, PyModule>) -> PyResult<()> {
    // VAD & audio analysis functions
    m.add_function(wrap_pyfunction!(vad::refine_timestamps, m)?)?;
    m.add_function(wrap_pyfunction!(vad::find_peak_voice_window, m)?)?;
    m.add_function(wrap_pyfunction!(vad::detect_voice_vad_pause_pcm, m)?)?;

    // Subtitle timing & generation functions
    m.add_function(wrap_pyfunction!(subtitle::optimize_subtitle_timing, m)?)?;
    m.add_function(wrap_pyfunction!(subtitle::format_srt_time, m)?)?;
    m.add_function(wrap_pyfunction!(subtitle::format_ass_time, m)?)?;
    m.add_function(wrap_pyfunction!(subtitle::build_srt_content, m)?)?;
    m.add_function(wrap_pyfunction!(subtitle::make_box_path, m)?)?;
    m.add_function(wrap_pyfunction!(subtitle::build_ass_content, m)?)?;

    // Frame difference & subtitle band detection functions
    m.add_function(wrap_pyfunction!(frame_diff::compute_frame_diff_mae, m)?)?;
    m.add_function(wrap_pyfunction!(frame_diff::compute_frame_diff_mae_array, m)?)?;
    m.add_function(wrap_pyfunction!(frame_diff::accumulate_row_activity, m)?)?;
    m.add_function(wrap_pyfunction!(frame_diff::detect_subtitle_band, m)?)?;

    // URL parsing, deduplication, HTTP Range download & cloud subtitle parsing functions
    m.add_function(wrap_pyfunction!(range_dl::parse_douyin_url, m)?)?;
    m.add_function(wrap_pyfunction!(range_dl::deduplicate_urls, m)?)?;
    m.add_function(wrap_pyfunction!(range_dl::probe_range_support, m)?)?;
    m.add_function(wrap_pyfunction!(range_dl::download_file_parallel, m)?)?;
    m.add_function(wrap_pyfunction!(
        range_dl::parse_subtitle_to_timestamped_lines,
        m
    )?)?;

    Ok(())
}
