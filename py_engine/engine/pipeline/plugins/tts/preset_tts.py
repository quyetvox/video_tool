import asyncio
import hashlib
import os
import re
import subprocess
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from engine.core.concurrency import ConcurrencyManager
from engine.pipeline.plugins.interfaces import TTSBase


def normalize_vietnamese_text(text: str) -> str:
    """Normalize symbols, currencies, percentages, and clean filler characters."""
    t = text.strip()
    if not t:
        return ""

    # Currency
    t = re.sub(r'(\d+)\s*\$', r'\1 đô la', t)
    t = re.sub(r'\$\s*(\d+)', r'\1 đô la', t)
    t = re.sub(r'(\d+)\s*k(?=\s|$|[.,!?])', r'\1 nghìn', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*tr(?=\s|$|[.,!?])', r'\1 triệu', t, flags=re.IGNORECASE)

    # Symbols & Units
    t = re.sub(r'(\d+)\s*%', r'\1 phần trăm', t)
    t = re.sub(r'(\d+)\s*km/h', r'\1 ki lô mét trên giờ', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*kg', r'\1 ki lô gam', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*m(?=\s|$|[.,!?])', r'\1 mét', t)

    # Common tech acronyms
    t = re.sub(r'\bAI\b', 'Ây Ai', t)
    t = re.sub(r'\bCEO\b', 'Si I Ô', t)

    # Clean multiple punctuation
    t = re.sub(r'[\~\|\^\*]', '', t)
    t = re.sub(r'\s+', ' ', t).strip()
    return t


def normalize_english_text(text: str) -> str:
    """Clean & normalize English text for natural TTS output."""
    t = text.strip()
    if not t:
        return ""
    # Currency
    t = re.sub(r'\$\s*(\d+(?:\.\d+)?)', r'\1 dollars', t)
    t = re.sub(r'(\d+(?:\.\d+)?)\s*\$', r'\1 dollars', t)
    t = re.sub(r'£\s*(\d+(?:\.\d+)?)', r'\1 pounds', t)
    t = re.sub(r'€\s*(\d+(?:\.\d+)?)', r'\1 euros', t)
    # Percentage
    t = re.sub(r'(\d+)\s*%', r'\1 percent', t)
    # Speed & measurement
    t = re.sub(r'(\d+)\s*km/h', r'\1 kilometers per hour', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*mph', r'\1 miles per hour', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*kg', r'\1 kilograms', t, flags=re.IGNORECASE)
    # Smart punctuation & quotes
    t = t.replace('“', '"').replace('”', '"').replace('‘', "'").replace('’', "'")
    t = t.replace('—', ' - ').replace('–', ' - ')
    t = re.sub(r'[\~\|\^\*#_`]', '', t)
    t = re.sub(r'\s+', ' ', t).strip()
    return t


def normalize_text_by_voice(text: str, voice: str) -> str:
    """Choose appropriate normalizer based on voice language."""
    v = (voice or "").lower()
    if v.startswith("en-") or "gtts_en" in v or "english" in v or "jenny" in v or "guy" in v or "aria" in v or "sonia" in v:
        return normalize_english_text(text)
    return normalize_vietnamese_text(text)


class Plugin(TTSBase):
    def __init__(self, config: Dict[str, Any] = None):
        super().__init__(config)
        self.cache_dir = Path.home() / ".subvideo" / "tts_cache"
        self.cache_dir.mkdir(parents=True, exist_ok=True)

    def _get_cache_path(self, text: str, voice: str, rate: str) -> Path:
        key = f"{text}_{voice}_{rate}".encode("utf-8")
        h = hashlib.md5(key).hexdigest()
        return self.cache_dir / f"{h}.mp3"

    def _synth_gtts_single(self, text: str, output_path: Path, lang: str = "vi") -> bool:
        norm_text = normalize_english_text(text) if lang == "en" else normalize_vietnamese_text(text)
        if not norm_text:
            return False

        cache_file = self._get_cache_path(norm_text, f"gtts_{lang}", "+0%")
        if cache_file.exists() and cache_file.stat().st_size > 500:
            try:
                import shutil
                shutil.copy2(cache_file, output_path)
                return True
            except Exception:
                pass

        try:
            from gtts import gTTS
            tts = gTTS(text=norm_text, lang=lang)
            tts.save(str(output_path))
            if output_path.exists() and output_path.stat().st_size > 500:
                try:
                    import shutil
                    shutil.copy2(output_path, cache_file)
                except Exception:
                    pass
                return True
        except Exception:
            pass
        return False

    def _resolve_voice(self, voice: Optional[str]) -> str:
        v = (voice or "vi-VN-BanMai").strip()
        v_lower = v.lower()
        # 0. Nhóm giọng VieNeu-TTS / Custom đã huấn luyện
        if v.startswith("custom:") or v.startswith("vieneu:") or v.startswith("rvc:"):
            return v
        try:
            from engine.features.voice_clone.voice_registry import VoiceProfileRegistry
            reg = VoiceProfileRegistry()
            if reg.voice_exists(v):
                return f"custom:{reg.resolve_voice_id(v)}"
        except Exception:
            pass
        # 1. Nhóm Ban Mai (Google TTS)
        if v_lower in ("vi-vn-banmai", "vi-banmai", "banmai", "gtts", "google", "vi_gtts", "vi", "default", "preset"):
            return "gtts_vi"
        # 2. Nhóm EdgeTTS Nam Minh
        if v_lower in ("vi-vn-namminhneural", "namminh", "male", "nam"):
            return "vi-VN-NamMinhNeural"
        # 3. Nhóm EdgeTTS Hoài My
        if v_lower in ("vi-vn-hoaimyneural", "hoaimy", "female", "nu"):
            return "vi-VN-HoaiMyNeural"
        # 4. Nhóm tiếng Anh (Aliases)
        if v_lower in ("en", "english", "en_default", "english_female"):
            return "en-US-JennyNeural"
        if v_lower in ("en_male", "english_male"):
            return "en-US-GuyNeural"
        if v_lower in ("gtts_en", "google_en", "en_gtts"):
            return "gtts_en"
        # Giữ nguyên mã EdgeTTS cụ thể (ví dụ: en-US-JennyNeural, en-GB-RyanNeural, ...)
        return voice or "gtts_vi"

    async def _async_synth_edge_single(
        self,
        sem: asyncio.Semaphore,
        text: str,
        output_path: Path,
        voice: str,
        rate: str = "+0%"
    ) -> bool:
        norm_text = normalize_text_by_voice(text, voice)
        if not norm_text or len(norm_text) < 1:
            return False

        resolved_voice = self._resolve_voice(voice)
        cache_file = self._get_cache_path(norm_text, resolved_voice, rate)
        if cache_file.exists() and cache_file.stat().st_size > 500:
            try:
                import shutil
                shutil.copy2(cache_file, output_path)
                return True
            except Exception:
                pass

        async with sem:
            for attempt in range(4):
                try:
                    import edge_tts
                    communicate = edge_tts.Communicate(norm_text, resolved_voice, rate=rate)
                    await communicate.save(str(output_path))
                    if output_path.exists() and output_path.stat().st_size > 500:
                        try:
                            import shutil
                            shutil.copy2(output_path, cache_file)
                        except Exception:
                            pass
                        return True
                    if output_path.exists() and output_path.stat().st_size <= 500:
                        output_path.unlink(missing_ok=True)
                except Exception:
                    if output_path.exists() and output_path.stat().st_size <= 500:
                        output_path.unlink(missing_ok=True)
                    import random
                    await asyncio.sleep(0.3 * (attempt + 1) + random.uniform(0.05, 0.15))

            # Resilient Fallback to gTTS if EdgeTTS failed (must honor target rate)
            try:
                from gtts import gTTS
                lang = "en" if (resolved_voice.lower().startswith("en-") or "english" in resolved_voice.lower() or "jenny" in resolved_voice.lower() or "guy" in resolved_voice.lower()) else "vi"
                loop = asyncio.get_event_loop()

                def _rate_to_speed(r_str: str) -> float:
                    try:
                        return max(0.25, 1.0 + float((r_str or "+0%").strip().rstrip("%")) / 100.0)
                    except Exception:
                        return 1.0

                def _atempo_chain(spd: float) -> str:
                    rem = max(0.25, float(spd))
                    parts = []
                    while rem > 2.0:
                        parts.append("atempo=2.0")
                        rem /= 2.0
                    while rem < 0.5:
                        parts.append("atempo=0.5")
                        rem /= 0.5
                    parts.append(f"atempo={rem:.3f}")
                    return ",".join(parts)

                fb_speed = _rate_to_speed(rate)

                def _run_gtts_fallback():
                    raw_tmp = output_path.with_suffix(f".fb_raw_{os.getpid()}.mp3")
                    try:
                        tts = gTTS(text=norm_text, lang=lang)
                        if abs(fb_speed - 1.0) > 0.01:
                            tts.save(str(raw_tmp))
                            if raw_tmp.exists() and raw_tmp.stat().st_size > 500:
                                subprocess.run(
                                    [
                                        "ffmpeg", "-y", "-loglevel", "error",
                                        "-i", str(raw_tmp),
                                        "-filter:a", _atempo_chain(fb_speed),
                                        "-acodec", "libmp3lame", "-q:a", "2",
                                        str(output_path),
                                    ],
                                    capture_output=True,
                                    check=False,
                                )
                        else:
                            tts.save(str(output_path))
                        return output_path.exists() and output_path.stat().st_size > 500
                    finally:
                        raw_tmp.unlink(missing_ok=True)

                ok = await loop.run_in_executor(None, _run_gtts_fallback)
                if ok and output_path.exists():
                    try:
                        import shutil
                        shutil.copy2(output_path, cache_file)
                    except Exception:
                        pass
                    return True
            except Exception:
                pass

        return False

    def synthesize_batch(
        self,
        items: List[Dict[str, Any]],
        default_voice: str = "vi",
        speed_factor: float = 1.0
    ) -> List[Tuple[int, Path, bool]]:
        """
        Synthesize multiple segments concurrently:
        - gTTS (Ban Mai): concurrent ThreadPoolExecutor
        - EdgeTTS (Hoài My / Nam Minh): concurrent asyncio Semaphore(N) with config-controlled concurrency
        """
        edge_items = []
        gtts_items = []
        custom_items = []

        cfg = self.config or {}
        concurrency = ConcurrencyManager.get_num_workers(cfg, override_key="tts_num_workers")
        concurrency = max(1, concurrency)

        for item in items:
            raw_v = item.get("voice") or default_voice
            resolved_v = self._resolve_voice(raw_v)
            if resolved_v.startswith("custom:") or resolved_v.startswith("vieneu:") or resolved_v.startswith("rvc:"):
                item["voice"] = resolved_v
                custom_items.append(item)
            elif resolved_v == "gtts_vi":
                item["voice"] = "gtts_vi"
                item["gtts_lang"] = "vi"
                gtts_items.append(item)
            elif resolved_v == "gtts_en":
                item["voice"] = "gtts_en"
                item["gtts_lang"] = "en"
                gtts_items.append(item)
            else:
                item["voice"] = resolved_v
                edge_items.append(item)

        results = {}

        # 1. Synthesize gTTS items in thread pool (only when explicitly requested)
        if gtts_items:
            from concurrent.futures import ThreadPoolExecutor
            with ThreadPoolExecutor(max_workers=concurrency) as pool:
                futures = {
                    pool.submit(self._synth_gtts_single, itm["text"], itm["output_path"], itm.get("gtts_lang", "vi")): (itm["id"], itm["output_path"])
                    for itm in gtts_items
                }
                for fut, (idx, out_p) in futures.items():
                    try:
                        ok = fut.result()
                        results[idx] = (idx, out_p, bool(ok and out_p.exists() and out_p.stat().st_size > 500))
                    except Exception:
                        results[idx] = (idx, out_p, False)

        # 2. Synthesize EdgeTTS items via asyncio with Semaphore(concurrency)
        if edge_items:
            async def _run_edge():
                sem = asyncio.Semaphore(concurrency)
                tasks = []

                async def _staggered_synth(s_sem, s_text, s_out, s_voice, s_rate, delay):
                    if delay > 0:
                        await asyncio.sleep(delay)
                    return await self._async_synth_edge_single(s_sem, s_text, s_out, s_voice, rate=s_rate)

                for seq_idx, item in enumerate(edge_items):
                    idx = item["id"]
                    text = item["text"]
                    out_p = item["output_path"]
                    voice = item.get("voice") or "vi-VN-HoaiMyNeural"
                    item_speed = float(item.get("speed_factor", speed_factor))
                    item_rate_percent = int(round((item_speed - 1.0) * 100))
                    item_rate_str = f"+{item_rate_percent}%" if item_rate_percent >= 0 else f"{item_rate_percent}%"
                    # Micro-stagger dispatch to prevent burst TLS/WSS handshake spikes
                    stagger_delay = 0.04 * (seq_idx % concurrency)
                    tasks.append((idx, out_p, _staggered_synth(sem, text, out_p, voice, item_rate_str, stagger_delay)))

                gathered = await asyncio.gather(*[t[2] for t in tasks], return_exceptions=True)
                for (idx, out_p, _), success in zip(tasks, gathered):
                    is_ok = bool(success is True and out_p.exists() and out_p.stat().st_size > 500)
                    results[idx] = (idx, out_p, is_ok)

            try:
                loop = asyncio.get_event_loop()
            except RuntimeError:
                loop = asyncio.new_event_loop()
                asyncio.set_event_loop(loop)
            if loop.is_running():
                from concurrent.futures import ThreadPoolExecutor
                def _thread_runner():
                    edge_loop = asyncio.new_event_loop()
                    asyncio.set_event_loop(edge_loop)
                    try:
                        edge_loop.run_until_complete(_run_edge())
                    finally:
                        edge_loop.close()
                try:
                    with ThreadPoolExecutor(max_workers=1) as pool:
                        pool.submit(_thread_runner).result(timeout=120)
                except Exception:
                    pass
            else:
                try:
                    loop.run_until_complete(_run_edge())
                except Exception:
                    asyncio.run(_run_edge())

        # 3. Synthesize Custom / Hybrid RVC items
        if custom_items:
            try:
                from engine.features.voice_clone.hybrid_tts import HybridTTS
                hybrid = HybridTTS.get_instance()
                for itm in custom_items:
                    idx = itm["id"]
                    out_p = itm["output_path"]
                    text = itm["text"]
                    voice = itm["voice"]
                    item_speed = float(itm.get("speed_factor", speed_factor))
                    try:
                        res_p = hybrid.synthesize_segment(text, out_p, voice=voice, speed_factor=item_speed)
                        is_ok = bool(res_p.exists() and res_p.stat().st_size > 500)
                        results[idx] = (idx, out_p, is_ok)
                    except Exception:
                        results[idx] = (idx, out_p, False)
            except Exception:
                for itm in custom_items:
                    results[itm["id"]] = (itm["id"], itm["output_path"], False)

        return [results[item["id"]] for item in items if item["id"] in results]

    def synthesize_segment(
        self,
        text: str,
        output_path: Path,
        voice: Optional[str] = None,
        speed_factor: Optional[float] = None,
    ) -> Path:
        selected_voice = voice or self.config.get("tts_voice", "vi")
        cfg_tts = self.config.get("tts") if isinstance(self.config.get("tts"), dict) else {}
        resolved_speed = (
            float(speed_factor)
            if speed_factor is not None
            else float(self.config.get("tts_speed_factor") or cfg_tts.get("speed_factor") or 1.0)
        )
        res = self.synthesize_batch(
            [{"id": 0, "text": text, "output_path": output_path, "voice": selected_voice, "speed_factor": resolved_speed}],
            default_voice=selected_voice,
            speed_factor=resolved_speed,
        )
        if res and res[0][2]:
            return output_path
        raise RuntimeError(f"TTS synthesis failed for text: '{text[:30]}...'")
