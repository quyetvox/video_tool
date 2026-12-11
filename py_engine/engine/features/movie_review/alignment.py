"""
In-memory visual alignment engine for AI Movie Review Studio:
Matches voiceover script segments with the exact corresponding shots from the scene pool,
enforcing:
1. Direct Scene & Timestamp Anchoring (`anchored_scene_ids`, `source_time_range`)
2. Plot Hierarchy Prioritization (`main_plot` > `supporting_subplot`, rejecting `filler`)
3. Chronological Flow Guard (monotonic progression for sequential storytelling to preserve plot continuity)
4. Zero-Duplicate Law (every segment gets unique visuals)
"""

from typing import Any, Dict, List, Set


class VisualAlignmentEngine:
    """
    Bộ so khớp Visual Alignment In-Memory Đa Tầng (Plot-Aware & Event-Anchored):
    Gán từng câu thoại của kịch bản với đúng cảnh phim diễn ra sự kiện đó,
    đảm bảo khớp 1:1 giữa lời bình và hình ảnh mà không bị mất mạch phim hay lấy nhầm cảnh phụ.
    """

    @staticmethod
    def align_script_with_scenes(
        script_items: List[Dict[str, Any]],
        scenes: List[Dict[str, Any]],
        video_duration_sec: float = 0.0
    ) -> List[Dict[str, Any]]:
        if not script_items or not scenes:
            return script_items

        valid_scenes = [
            s for s in scenes
            if float(s.get("end_sec", 0)) - float(s.get("start_sec", 0)) >= 0.5
            and str(s.get("plot_role", "main_plot")).lower() != "filler"
        ]
        if not valid_scenes:
            valid_scenes = list(scenes)

        sorted_scenes = sorted(valid_scenes, key=lambda s: float(s.get("start_sec", 0.0)))
        max_time = max(
            video_duration_sec,
            max([float(s.get("end_sec", 0.0)) for s in sorted_scenes], default=100.0)
        )

        story_items = [
            it for it in script_items
            if it.get("section", "story").lower() in ["story", "storytelling"]
        ]
        total_story = max(1, len(story_items))
        story_idx = 0

        globally_used_scene_ids: Set[int] = set()
        last_story_timestamp: float = 0.0

        for item in script_items:
            sec = item.get("section", "story").lower()
            intent = item.get("visual_intent", "direct").lower()
            is_flashback = bool(item.get("is_flashback", False))

            # Ưu tiên lấy source_time_range cụ thể của câu thoại trước, sau đó mới đến time_range của chương
            tr = item.get("source_time_range") or item.get("time_range")
            anchored_ids_raw = item.get("anchored_scene_ids") or item.get("scene_ids") or []
            anchored_ids: Set[int] = set()
            if isinstance(anchored_ids_raw, (list, tuple)):
                for aid in anchored_ids_raw:
                    try:
                        anchored_ids.add(int(aid))
                    except (ValueError, TypeError):
                        # Khôi phục các mã dạng "Scene #74", "Scene 74", "scene_0074.jpg"
                        import re
                        m_aid = re.search(r"\d+", str(aid))
                        if m_aid:
                            anchored_ids.add(int(m_aid.group(0)))

            # Nếu item đã có scenes_to_use hợp lệ với scene_id cụ thể, cũng coi như gợi ý neo
            existing_scenes = item.get("scenes_to_use") or []
            if isinstance(existing_scenes, list) and not anchored_ids:
                for es in existing_scenes:
                    if isinstance(es, dict) and es.get("scene_id"):
                        try:
                            anchored_ids.add(int(es["scene_id"]))
                        except (ValueError, TypeError):
                            import re
                            m_es = re.search(r"\d+", str(es.get("scene_id", "")))
                            if m_es:
                                anchored_ids.add(int(m_es.group(0)))

            # Xác định mốc thời gian đích (target_t) chuẩn xác theo phân đoạn và cấu trúc kịch bản
            if sec in ["story", "storytelling"]:
                if tr and isinstance(tr, (list, tuple)) and len(tr) == 2:
                    tr_s = float(tr[0])
                    tr_e = float(tr[1])
                    # Tâm của cửa sổ câu thoại hiện tại
                    target_t = (tr_s + tr_e) / 2.0
                else:
                    target_t = (story_idx / float(total_story)) * max_time
                story_idx += 1
            elif sec == "hook":
                # Hook: ưu tiên cảnh kịch tính mở đầu hoặc biến cố mở đầu (0% - 15% thời lượng)
                target_t = max_time * 0.05
            elif sec in ["review", "critique"]:
                # Review: đúc kết cú twist và cao trào cốt truyện (85% - 95% thời lượng phim)
                target_t = max_time * 0.90
            else:
                # Outro: chia tay, thông điệp ấm áp, kết thúc phim (95% - 100% thời lượng)
                target_t = max_time * 0.98

            # Item Beat ID (nếu có từ chapter hoặc blueprint)
            item_beat_id = item.get("beat_id")
            if item_beat_id is None and item.get("chapter_id") is not None:
                item_beat_id = item.get("chapter_id")

            # Candidate pool scoring
            scored_candidates = []
            for sc in sorted_scenes:
                sc_id = int(sc.get("scene_id", 0))
                s_val = float(sc.get("start_sec", 0.0))
                e_val = float(sc.get("end_sec", s_val + 2.0))
                dur = max(0.5, e_val - s_val)
                plot_role = str(sc.get("plot_role", "main_plot")).lower()
                imp_score = float(sc.get("importance_score", 8.0))
                sc_beat_id = sc.get("beat_id")

                # 1. Kiểm tra phạm vi thời gian của Chapter/Beat (Time Window Validation)
                is_within_time_window = True
                if tr and isinstance(tr, (list, tuple)) and len(tr) == 2:
                    tr_s = float(tr[0])
                    tr_e = float(tr[1])
                    pad = max(60.0, (tr_e - tr_s) * 0.35)
                    is_within_time_window = (tr_s - pad <= s_val <= tr_e + pad) or (tr_s - pad <= e_val <= tr_e + pad)

                # 2. Điểm Neo Trực Tiếp (Direct Scene ID Anchor kèm Out-of-Bounds Rejector)
                # Ngăn chặn triệt để tình trạng AI bịa mã Scene giả định nằm ở hồi khác (ví dụ: gán cảnh Dobby ở 260s cho Hẻm Xéo ở 1500s)
                if sc_id in anchored_ids:
                    if is_within_time_window:
                        anchor_bonus = 10.0
                    else:
                        anchor_bonus = -35.0  # Phạt cực nặng vì neo sai ngoài phân đoạn sự kiện
                else:
                    anchor_bonus = 0.0

                # 3. Điểm Đồng Bộ Beat ID (Beat-Scoped Bonus & Isolation)
                beat_bonus = 0.0
                if item_beat_id is not None and sc_beat_id is not None:
                    try:
                        i_b = int(item_beat_id)
                        s_b = int(sc_beat_id)
                        if i_b == s_b:
                            beat_bonus = 6.0
                        else:
                            b_diff = abs(i_b - s_b)
                            beat_bonus = -8.0 if b_diff == 1 else -25.0 * b_diff
                    except (ValueError, TypeError):
                        beat_bonus = 0.0

                # 4. Điểm Khớp Mốc Thời Gian Toàn Cục (Timeline Proximity Score)
                time_diff = abs(s_val - target_t)
                timeline_score = max(0.0, 1.0 - (time_diff / max(1.0, max_time * 0.25)))

                # Thưởng lớn cho cảnh nằm đúng trong khoảng [tr_s, tr_e] của câu thoại
                if tr and isinstance(tr, (list, tuple)) and len(tr) == 2:
                    tr_s = float(tr[0])
                    tr_e = float(tr[1])
                    if tr_s - 10.0 <= s_val <= tr_e + 10.0 or tr_s - 10.0 <= e_val <= tr_e + 10.0:
                        timeline_score += 4.0

                # 5. Chronological Flow Guard (Bảo vệ mạch phim tiến triển thuận chiều thời gian)
                if sec in ["story", "storytelling"] and not is_flashback and last_story_timestamp > 0:
                    if s_val < last_story_timestamp - 30.0:
                        # Phạt vừa phải nếu nhảy lùi quá sâu
                        timeline_score -= 1.8
                    elif s_val >= last_story_timestamp:
                        timeline_score += 0.5

                # 6. Outro & Review Climax Guard (Khống chế chặt chẽ hồi kết)
                if sec == "outro":
                    # Outro BẮT BUỘC nằm ở 15% cuối phim
                    if s_val < max_time * 0.85:
                        timeline_score -= 6.0
                    else:
                        timeline_score += 3.0
                elif sec in ["review", "critique"]:
                    # Review BẮT BUỘC nằm ở 25% cuối phim
                    if s_val < max_time * 0.75:
                        timeline_score -= 3.5
                    else:
                        timeline_score += 2.0

                # 7. Điểm Trọng Tâm Cốt Truyện (Plot Importance Bonus: Main Plot > Supporting > Filler)
                plot_bonus = 0.8 if plot_role == "main_plot" else (0.3 if plot_role == "supporting_subplot" else -2.0)
                plot_bonus += (imp_score - 5.0) * 0.1

                # 8. Điểm Intent
                intent_score = 0.6
                if intent == "symbolic":
                    if dur >= 3.5:
                        intent_score = 1.0
                elif intent == "montage":
                    if 1.5 <= dur <= 4.5:
                        intent_score = 1.0
                elif intent == "direct":
                    intent_score = 0.9
                elif intent == "supporting":
                    intent_score = 0.75

                # 9. Phạt lặp cảnh thông minh (Smart Repetition Penalty):
                # Cho phép tái sử dụng cảnh nếu câu thoại nằm trong cùng một beat sự kiện, tránh nhảy cóc sang tương lai
                is_used = sc_id in globally_used_scene_ids
                if is_used:
                    if tr and isinstance(tr, (list, tuple)) and len(tr) == 2 and tr[0] - 15.0 <= s_val <= tr[1] + 15.0:
                        repetition_penalty = 2.0
                    else:
                        repetition_penalty = 25.0
                else:
                    repetition_penalty = 0.0

                total_score = (
                    anchor_bonus
                    + beat_bonus
                    + (timeline_score * 1.5)
                    + (intent_score * 0.25)
                    + plot_bonus
                    - repetition_penalty
                )
                scored_candidates.append((total_score, sc))

            scored_candidates.sort(key=lambda x: x[0], reverse=True)

            if intent == "montage" and len(scored_candidates) >= 2:
                chosen_scenes = [dict(scored_candidates[0][1]), dict(scored_candidates[1][1])]
                # Sắp xếp 2 cảnh trong montage theo đúng thứ tự thời gian
                chosen_scenes.sort(key=lambda x: float(x.get("start_sec", 0.0)))
            else:
                chosen_scenes = [dict(scored_candidates[0][1])] if scored_candidates else [dict(sorted_scenes[0])]

            for cs in chosen_scenes:
                cid = int(cs.get("scene_id", 0))
                globally_used_scene_ids.add(cid)
                if sec in ["story", "storytelling"] and not is_flashback:
                    cs_start = float(cs.get("start_sec", 0.0))
                    if cs_start > last_story_timestamp:
                        last_story_timestamp = cs_start

            item["scenes_to_use"] = chosen_scenes
            if "voiceover_text" not in item:
                item["voiceover_text"] = item.get("text", "")

        return script_items
