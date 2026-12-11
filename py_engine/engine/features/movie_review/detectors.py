"""
Targeted scene detector, HTTP Range Stream keyframe extractor, and Contact Sheet Grid builder
for AI Movie Review Studio.
Supports:
- Fast keyframe extraction from both local files and remote CDN stream URLs (via pre-input -ss HTTP Range Seek).
- Filtering out filler beats (`plot_role == 'filler'`), prioritizing `main_plot` and high-importance beats.
- Building timestamped Contact Sheet Grids (4x4 composite images with "Scene #ID | MM:SS" badges)
  so Gemini can visually inspect 32-64 scenes in just 2-4 image tokens for 1:1 visual-voiceover alignment.
"""

import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any, Dict, List, Optional

from engine.shared.ffmpeg_utils import FFmpegUtils
from .common import emit_log, emit_progress
from .stream_resolver import RemoteStreamContext, is_remote_url


class TargetedSceneDetector:
    """Quét cảnh trên các mốc thời gian cốt truyện trọng tâm (hỗ trợ cả Local File & Remote Stream URL)."""

    @staticmethod
    def _build_keyframe_cmd(
        video_path: Path | str,
        mid_sec: float,
        img_path: Path,
        stream_ctx: Optional[RemoteStreamContext] = None,
    ) -> List[str]:
        if stream_ctx is not None:
            input_args = stream_ctx.build_ffmpeg_input_args(use_audio_stream=False, seek_sec=mid_sec)
            return [
                "ffmpeg", "-y",
                *input_args,
                "-vframes", "1",
                "-vf", "scale=-2:360",
                "-q:v", "3",
                str(img_path),
            ]
        return [
            "ffmpeg", "-y",
            "-ss", f"{mid_sec:.3f}",
            "-i", str(video_path),
            "-vframes", "1",
            "-vf", "scale=-2:360",
            "-q:v", "3",
            str(img_path),
        ]

    @staticmethod
    def detect_scenes_pure_ffmpeg(
        video_path: Path | str,
        start_sec: float,
        end_sec: float,
        start_scene_id: int,
        output_dir: Path,
        max_scenes_per_range: int = 8,
        stream_ctx: Optional[RemoteStreamContext] = None,
        num_workers: int = 4,
    ) -> List[Dict[str, Any]]:
        """Trích xuất các cảnh logic tự nhiên (3.5s - 8.0s) kèm HTTP Range Seek siêu tốc."""
        duration = max(1.0, end_sec - start_sec)
        scenes = []
        workers = max(1, min(16, int(num_workers or 4)))

        step = max(3.5, min(8.0, duration / max(1, max_scenes_per_range)))
        curr = start_sec
        scene_idx = start_scene_id

        tasks = []
        while curr < end_sec:
            sc_start = curr
            sc_end = min(end_sec, curr + step)
            sc_dur = sc_end - sc_start
            mid_sec = sc_start + (sc_dur / 2.0)

            img_name = f"scene_{scene_idx:04d}.jpg"
            img_path = output_dir / img_name
            cmd = TargetedSceneDetector._build_keyframe_cmd(
                video_path=video_path,
                mid_sec=mid_sec,
                img_path=img_path,
                stream_ctx=stream_ctx,
            )
            tasks.append((scene_idx, sc_start, sc_end, sc_dur, img_path, cmd))
            scene_idx += 1
            curr += step

        if len(tasks) > 1 and workers > 1:
            with ThreadPoolExecutor(max_workers=min(workers, len(tasks))) as pool:
                list(pool.map(lambda t: subprocess.run(t[5], capture_output=True), tasks))
        else:
            for t in tasks:
                subprocess.run(t[5], capture_output=True)

        # Lấy ảnh đại diện fallback an toàn nếu có frame nào bị lỗi mạng
        first_valid_img: Optional[str] = None
        for t in tasks:
            if t[4].exists() and t[4].stat().st_size > 0:
                first_valid_img = str(t[4].name)
                break

        for idx_val, sc_start, sc_end, sc_dur, img_path, _ in tasks:
            has_own = img_path.exists() and img_path.stat().st_size > 0
            eff_img = str(img_path.name) if has_own else first_valid_img
            if eff_img:
                scenes.append({
                    "scene_id": idx_val,
                    "start_sec": round(sc_start, 2),
                    "end_sec": round(sc_end, 2),
                    "duration": round(sc_dur, 2),
                    "image_path": eff_img,
                })

        return scenes

    @staticmethod
    def detect_scenes_for_ranges(
        video_path: Path | str,
        ranges: List[Dict[str, Any]],
        output_dir: Path,
        max_total_scenes: int = 450,
        target_shots: int = 150,
        stream_ctx: Optional[RemoteStreamContext] = None,
        num_workers: int = 4,
    ) -> List[Dict[str, Any]]:
        """
        Quét và trích xuất keyframes cho các mốc cốt truyện trọng tâm:
        - Tự động lọc bỏ các phân cảnh phụ/râu ria có `plot_role == 'filler'`.
        - Giữ nguyên metadata `plot_role`, `importance_score`, `beat_id` và `description` trên từng scene
          để phục vụ thuật toán khớp cảnh 1:1.
        """
        output_dir.mkdir(parents=True, exist_ok=True)
        all_scenes = []
        next_id = 1

        # Lọc bỏ các mốc filler nếu AI đã phân loại
        active_ranges = [
            r for r in (ranges or [])
            if str(r.get("plot_role", "main_plot")).lower() != "filler"
            and int(r.get("importance_score", 8)) >= 5
        ]
        if not active_ranges:
            active_ranges = list(ranges or [])

        min_needed = max(target_shots + 20, 120)
        max_total_scenes = max(max_total_scenes, min_needed + 50)
        total_ranges = len(active_ranges)
        scenes_per_range = max(5, int(min_needed / max(1, total_ranges)))

        for i, r in enumerate(active_ranges):
            s_val = float(r.get("start_sec", 0))
            e_val = float(r.get("end_sec", s_val + 10))
            if e_val <= s_val:
                continue

            emit_progress(
                0.2 + 0.25 * ((i + 1) / max(1, total_ranges)),
                f"Đang quét cảnh trọng tâm mốc {i+1}/{total_ranges} ({s_val:.0f}s - {e_val:.0f}s)..."
            )

            # Ưu tiên cấp nhiều cảnh hơn cho main_plot có điểm quan trọng cao
            imp = int(r.get("importance_score", 8))
            role = str(r.get("plot_role", "main_plot")).lower()
            range_quota = scenes_per_range + (2 if role == "main_plot" and imp >= 9 else 0)

            extra_kw: Dict[str, Any] = {}
            if stream_ctx is not None:
                extra_kw["stream_ctx"] = stream_ctx
            if num_workers != 4:
                extra_kw["num_workers"] = num_workers
            scs = TargetedSceneDetector.detect_scenes_pure_ffmpeg(
                video_path=video_path,
                start_sec=s_val,
                end_sec=e_val,
                start_scene_id=next_id,
                output_dir=output_dir,
                max_scenes_per_range=range_quota,
                **extra_kw,
            )
            for s in scs:
                s["act"] = r.get("act", "storytelling")
                s["plot_role"] = role
                s["importance_score"] = imp
                s["beat_id"] = r.get("id", i + 1)
                s["beat_description"] = r.get("description", "")
                all_scenes.append(s)
                next_id += 1

            if len(all_scenes) >= max_total_scenes:
                break

        # TỰ ĐỘNG BÙ ĐẮP (AUTO-FILL): Nếu chưa đủ min_needed cảnh, quét bổ sung đều trên timeline
        if len(all_scenes) < min_needed:
            emit_log("info", f"Số cảnh quét được ({len(all_scenes)}) chưa đủ {min_needed}, tự động quét bù cảnh trên timeline...")
            total_dur = 0.0
            if stream_ctx is not None and stream_ctx.duration > 0:
                total_dur = stream_ctx.duration
            else:
                try:
                    probe = FFmpegUtils.probe(Path(str(video_path)))
                    total_dur = float(probe.get("format", {}).get("duration", 0))
                except Exception:
                    total_dur = 0.0

            if total_dur > 30:
                missing = min_needed - len(all_scenes)
                step_fill = total_dur / max(1, missing * 2)
                candidate_idx = 0
                fill_tasks = []
                planned_starts = [s["start_sec"] for s in all_scenes]
                while len(fill_tasks) < missing and candidate_idx < missing * 4:
                    fill_start = round((candidate_idx + 0.5) * step_fill, 2)
                    candidate_idx += 1
                    if fill_start >= total_dur - 4.0:
                        break
                    fill_end = round(min(total_dur, fill_start + 6.0), 2)
                    overlap = any(abs(ps - fill_start) < 3.5 for ps in planned_starts)
                    if not overlap and fill_end > fill_start:
                        planned_starts.append(fill_start)
                        mid_sec = fill_start + (fill_end - fill_start) / 2.0
                        img_name = f"scene_{next_id:04d}.jpg"
                        img_path = output_dir / img_name
                        cmd = TargetedSceneDetector._build_keyframe_cmd(
                            video_path=video_path,
                            mid_sec=mid_sec,
                            img_path=img_path,
                            stream_ctx=stream_ctx,
                        )
                        fill_tasks.append((next_id, fill_start, fill_end, img_path, cmd))
                        next_id += 1

                workers = max(1, min(16, int(num_workers or 4)))
                if len(fill_tasks) > 1 and workers > 1:
                    with ThreadPoolExecutor(max_workers=min(workers, len(fill_tasks))) as pool:
                        list(pool.map(lambda ft: subprocess.run(ft[4], capture_output=True), fill_tasks))
                else:
                    for ft in fill_tasks:
                        subprocess.run(ft[4], capture_output=True)

                for sc_id_val, fill_start, fill_end, img_path, _ in fill_tasks:
                    if img_path.exists() and img_path.stat().st_size > 0:
                        all_scenes.append({
                            "scene_id": sc_id_val,
                            "start_sec": fill_start,
                            "end_sec": fill_end,
                            "duration": round(fill_end - fill_start, 2),
                            "image_path": str(img_path.name),
                            "act": "storytelling",
                            "plot_role": "supporting_subplot",
                            "importance_score": 6,
                        })

        # Sắp xếp lại theo start_sec và đánh lại scene_id tuần tự 1, 2, 3...
        all_scenes.sort(key=lambda s: s["start_sec"])
        for idx, sc in enumerate(all_scenes):
            sc["scene_id"] = idx + 1

        emit_log("success", f"Đã trích xuất thành công {len(all_scenes)} keyframes đại diện (đủ cho {target_shots} shots).")
        return all_scenes

    @staticmethod
    def build_contact_sheets(
        scenes: List[Dict[str, Any]],
        keyframes_dir: Path,
        max_sheets: int = 3,
        grid_cols: int = 4,
        grid_rows: int = 4,
    ) -> List[Path]:
        """
        Tạo các tấm ảnh lưới Contact Sheet (4x4 = 16 cảnh/tấm) có đóng dấu nhãn 'ID #X | MM:SS'
        để gửi kèm lên Gemini Cloud Free:
        - Giúp AI nhìn thấy trực diện tới 48 phân cảnh quan trọng nhất chỉ với 3 image tokens!
        - Đảm bảo AI gán đúng scene_id cho đúng câu thoại đang miêu tả sự kiện đó.
        """
        if not scenes or not keyframes_dir.is_dir():
            return []

        try:
            from PIL import Image, ImageDraw
        except ImportError:
            return []

        # Chọn lọc các cảnh đại diện trải đều (ưu tiên main_plot, loại bỏ ảnh trùng)
        seen_imgs = set()
        valid_scenes = []
        for s in scenes:
            img_name = str(s.get("image_path") or "")
            if img_name and img_name not in seen_imgs and (keyframes_dir / img_name).is_file():
                seen_imgs.add(img_name)
                valid_scenes.append(s)
        if not valid_scenes:
            return []

        per_sheet = grid_cols * grid_rows
        max_total = max_sheets * per_sheet
        if len(valid_scenes) > max_total:
            step = len(valid_scenes) / float(max_total)
            sampled = [valid_scenes[int(i * step)] for i in range(max_total)]
        else:
            sampled = valid_scenes

        cell_w, cell_h = 320, 180
        sheet_paths: List[Path] = []

        for sheet_idx in range(0, len(sampled), per_sheet):
            batch = sampled[sheet_idx : sheet_idx + per_sheet]
            if not batch:
                continue
            sheet_img = Image.new("RGB", (grid_cols * cell_w, grid_rows * cell_h), (18, 18, 22))
            draw = ImageDraw.Draw(sheet_img)

            for idx, sc in enumerate(batch):
                r = idx // grid_cols
                c = idx % grid_cols
                x0 = c * cell_w
                y0 = r * cell_h
                img_file = keyframes_dir / str(sc["image_path"])
                try:
                    with Image.open(img_file) as im:
                        im_resized = im.convert("RGB").resize((cell_w - 4, cell_h - 4))
                        sheet_img.paste(im_resized, (x0 + 2, y0 + 2))
                except Exception:
                    continue

                sc_id = sc.get("scene_id", 0)
                s_sec = float(sc.get("start_sec", 0.0))
                mm = int(s_sec // 60)
                ss = int(s_sec % 60)
                label = f"#{sc_id} ({mm:02d}:{ss:02d})"

                # Vẽ hộp nhãn góc trên trái
                draw.rectangle([x0 + 4, y0 + 4, x0 + 118, y0 + 26], fill=(0, 0, 0))
                draw.text((x0 + 8, y0 + 8), label, fill=(255, 230, 0))

            out_sheet = keyframes_dir / f"contact_sheet_{(sheet_idx // per_sheet) + 1:02d}.jpg"
            try:
                sheet_img.save(out_sheet, format="JPEG", quality=82)
                if out_sheet.is_file() and out_sheet.stat().st_size > 0:
                    sheet_paths.append(out_sheet)
            except Exception:
                pass

        return sheet_paths
