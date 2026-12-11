#!/usr/bin/env python3
"""
Unit tests for media_link_tool.py
"""

import unittest
from pathlib import Path
import sys
import os

# Add py_engine/tools to sys.path
engine_dir = Path(__file__).resolve().parent.parent
tools_dir = engine_dir / "tools"
sys.path.insert(0, str(tools_dir))

from media_link_tool import (
    sanitize_filename,
    format_bytes,
    format_speed,
    format_eta,
    is_direct_media_url,
    normalize_douyin_url,
    extract_douyin_channel_id,
    probe_url,
)


class TestMediaLinkTool(unittest.TestCase):
    def test_sanitize_filename(self):
        self.assertEqual(sanitize_filename('Naruto Shippuden: Episode 1/2?'), 'Naruto Shippuden_ Episode 1_2_')
        self.assertEqual(sanitize_filename('   Simple Movie   '), 'Simple Movie')
        self.assertTrue(sanitize_filename('').startswith('video_'))

    def test_format_helpers(self):
        self.assertEqual(format_bytes(1024 * 1024), '1.0 MB')
        self.assertEqual(format_speed(2.5 * 1024 * 1024), '2.5 MB/s')
        self.assertEqual(format_eta(65), '01:05')
        self.assertEqual(format_eta(3665), '01:01:05')

    def test_is_direct_media_url(self):
        self.assertTrue(is_direct_media_url('https://cdn.example.com/videos/movie.mp4?token=123'))
        self.assertTrue(is_direct_media_url('http://storage.com/clip.mkv'))
        self.assertFalse(is_direct_media_url('https://www.youtube.com/watch?v=dQw4w9WgXcQ'))
        self.assertFalse(is_direct_media_url('https://v.douyin.com/abcxyz/'))

    def test_probe_invalid_url(self):
        res = probe_url('not_a_valid_url')
        self.assertFalse(res['success'])
        self.assertIn('error', res)

    def test_probe_dash_stream_with_audio_and_headers(self):
        from unittest.mock import patch, MagicMock
        fake_info = {
            "title": "Bilibili Test Video",
            "duration": 120.0,
            "thumbnail": "https://example.com/thumb.jpg",
            "http_headers": {"Referer": "https://www.bilibili.com/video/BV12345"},
            "formats": [
                {"vcodec": "avc1.64001F", "acodec": "none", "height": 1080, "url": "https://cdn.example.com/video_1080p.m4s"},
                {"vcodec": "none", "acodec": "mp4a.40.2", "abr": 128, "url": "https://cdn.example.com/audio_128k.m4s"},
            ]
        }
        with patch('media_link_tool.yt_dlp.YoutubeDL') as mock_ydl:
            mock_inst = MagicMock()
            mock_inst.extract_info.return_value = fake_info
            mock_ydl.return_value.__enter__.return_value = mock_inst

            res = probe_url("https://www.bilibili.com/video/BV12345")
            self.assertTrue(res['success'])
            self.assertEqual(res['stream_url'], "https://cdn.example.com/video_1080p.m4s")
            self.assertEqual(res['audio_url'], "https://cdn.example.com/audio_128k.m4s")
    def test_find_ffmpeg(self):
        from media_link_tool import find_ffmpeg
        ffmpeg_bin = find_ffmpeg()
        if ffmpeg_bin:
            self.assertTrue(os.path.exists(ffmpeg_bin))
            self.assertIn(str(Path(ffmpeg_bin).parent), os.environ["PATH"])

    def test_normalize_douyin_url(self):
        self.assertEqual(
            normalize_douyin_url(
                'https://www.douyin.com/user/MS4wLjABAAAAonCqxl?from_tab_name=main&vid=7713377803705568547'
            ),
            'https://www.douyin.com/video/7713377803705568547',
        )
        self.assertEqual(
            normalize_douyin_url('https://www.douyin.com/discover?modal_id=7390000000000000000'),
            'https://www.douyin.com/video/7390000000000000000',
        )
        self.assertEqual(
            normalize_douyin_url('https://www.iesdouyin.com/share/video/7390000000000000000/?region=CN'),
            'https://www.douyin.com/video/7390000000000000000',
        )
        yt = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'
        self.assertEqual(normalize_douyin_url(yt), yt)

    def test_probe_douyin_vid_normalizes_and_retries_cookies(self):
        from unittest.mock import patch, MagicMock
        orig = 'https://www.douyin.com/user/MS4wLjABAAAA?from_tab_name=main&vid=7713377803705568547'
        fake_info = {
            'title': 'Douyin Test',
            'duration': 15.0,
            'formats': [
                {'ext': 'mp4', 'vcodec': 'h264', 'acodec': 'aac', 'height': 1080, 'url': 'https://cdn.example.com/v.mp4'}
            ],
        }
        seen_urls = []

        def make_ydl(opts):
            inst = MagicMock()
            def extract(u, download=False):
                seen_urls.append((u, opts.get('cookiesfrombrowser')))
                if not opts.get('cookiesfrombrowser'):
                    raise Exception('Fresh cookies (not necessarily logged in) are needed')
                return fake_info
            inst.extract_info.side_effect = extract
            ctx = MagicMock()
            ctx.__enter__.return_value = inst
            return ctx

        with patch('media_link_tool.yt_dlp.YoutubeDL', side_effect=make_ydl), \
             patch('media_link_tool._iter_douyin_cookie_opts', return_value=[{'cookiesfrombrowser': ('chrome',)}]):
            res = probe_url(orig)

        self.assertTrue(res['success'])
        self.assertEqual(res['raw_url'], orig)
        self.assertEqual(res['stream_url'], 'https://cdn.example.com/v.mp4')
        self.assertEqual(seen_urls, [
            ('https://www.douyin.com/video/7713377803705568547', None),
            ('https://www.douyin.com/video/7713377803705568547', ('chrome',)),
        ])

    def test_probe_douyin_cookie_error_message(self):
        from unittest.mock import patch
        orig = 'https://www.douyin.com/user/MS4wLjABAAAA?vid=7713377803705568547'
        with patch('media_link_tool.yt_dlp.YoutubeDL') as mock_ydl, \
             patch('media_link_tool._iter_douyin_cookie_opts', return_value=[]), \
             patch('media_link_tool._probe_douyin_with_playwright', return_value=None):
            mock_ydl.return_value.__enter__.return_value.extract_info.side_effect = Exception(
                'Fresh cookies (not necessarily logged in) are needed'
            )
            res = probe_url(orig)

        self.assertFalse(res['success'])
        self.assertIn('cookie trình duyệt', res['error'])

    def test_probe_douyin_playwright_fallback_on_modal_url(self):
        from unittest.mock import patch
        orig = (
            'https://www.douyin.com/user/MS4wLjABAAAAonCqxl'
            '?from_tab_name=main&modal_id=7621030980777757992&showSubTab=compilation&vid=7713377803705568547'
        )
        self.assertEqual(
            normalize_douyin_url(orig),
            'https://www.douyin.com/video/7621030980777757992',
        )
        pw_payload = {
            'success': True,
            'title': '托卡马克装置到底有多疯狂',
            'duration': 317.2,
            'thumbnail': '',
            'stream_url': 'https://v26-webf.douyinvod.com/video.mp4',
            'audio_url': 'https://v26-webf.douyinvod.com/audio.m4a',
            'http_headers': {'Referer': 'https://www.douyin.com/'},
            'raw_url': orig,
            'source': 'playwright_douyin',
        }
        with patch('media_link_tool.yt_dlp.YoutubeDL') as mock_ydl, \
             patch('media_link_tool._iter_douyin_cookie_opts', return_value=[]), \
             patch('media_link_tool._probe_douyin_with_playwright', return_value=pw_payload) as mock_pw:
            mock_ydl.return_value.__enter__.return_value.extract_info.side_effect = Exception(
                'Fresh cookies (not necessarily logged in) are needed'
            )
            res = probe_url(orig)

        self.assertTrue(res['success'])
        self.assertEqual(res['source'], 'playwright_douyin')
        self.assertEqual(res['stream_url'], 'https://v26-webf.douyinvod.com/video.mp4')
        self.assertEqual(res['audio_url'], 'https://v26-webf.douyinvod.com/audio.m4a')
        mock_pw.assert_called_once_with(orig, 'https://www.douyin.com/video/7621030980777757992')

    def test_download_url_uses_playwright_dash_mux(self):
        import tempfile
        from unittest.mock import patch, MagicMock
        from media_link_tool import download_url

        orig = 'https://www.douyin.com/video/7621030980777757992'
        pw_payload = {
            'success': True,
            'title': 'Douyin DASH Video',
            'duration': 10.0,
            'thumbnail': '',
            'stream_url': 'https://v26-webf.douyinvod.com/v.mp4',
            'audio_url': 'https://v26-webf.douyinvod.com/a.m4a',
            'http_headers': {'Referer': 'https://www.douyin.com/'},
            'raw_url': orig,
            'source': 'playwright_douyin',
        }

        def fake_dl(url, target_file, headers=None, progress_range=(0.0, 100.0), emit_completed=True):
            Path(target_file).write_bytes(b'dummy')
            return {'success': True, 'file_path': str(target_file), 'filename': Path(target_file).name, 'size_bytes': 5}

        def fake_ffmpeg(cmd, capture_output=True, text=True, timeout=180):
            Path(cmd[-1]).write_bytes(b'muxed_mp4_bytes')
            return MagicMock(returncode=0, stderr='')

        with tempfile.TemporaryDirectory() as tmpdir:
            with patch('media_link_tool.probe_url', return_value=pw_payload), \
                 patch('media_link_tool._download_direct_fallback', side_effect=fake_dl) as mock_dl, \
                 patch('media_link_tool.find_ffmpeg', return_value='/usr/local/bin/ffmpeg'), \
                 patch('subprocess.run', side_effect=fake_ffmpeg):
                res = download_url(orig, tmpdir)

            self.assertTrue(res['success'])
            self.assertTrue(Path(res['file_path']).exists())
            self.assertEqual(mock_dl.call_count, 2)

    def test_extract_douyin_channel_id(self):
        self.assertEqual(
            extract_douyin_channel_id('https://www.douyin.com/user/MS4wLjABAAAAonCqxl?from_tab_name=main'),
            'MS4wLjABAAAAonCqxl',
        )
        self.assertIsNone(
            extract_douyin_channel_id('https://www.douyin.com/user/MS4wLjABAAAAonCqxl?vid=7713377803705568547')
        )
        self.assertIsNone(
            extract_douyin_channel_id('https://www.douyin.com/video/7713377803705568547')
        )

    def test_probe_douyin_channel_success(self):
        import io
        import json
        from unittest.mock import patch

        channel_url = 'https://www.douyin.com/user/MS4wLjABAAAAonCqxl?from_tab_name=main'
        fake_payload = {
            'has_more': False,
            'max_cursor': 0,
            'aweme_list': [
                {
                    'aweme_id': '7713377803705568547',
                    'desc': 'Video kênh 1',
                    'video': {
                        'duration': 12500,
                        'bit_rate': [
                            {'bit_rate': 500000, 'play_addr': {'url_list': ['http://v3.douyinvod.com/low.mp4']}},
                            {'bit_rate': 1800000, 'play_addr': {'url_list': ['http://v3.douyinvod.com/high.mp4']}},
                        ],
                        'cover': {'url_list': ['https://p3.douyinpic.com/thumb.jpg']},
                    },
                }
            ],
        }

        class _FakeResp(io.BytesIO):
            def __enter__(self):
                return self
            def __exit__(self, *args):
                return False

        with patch('media_link_tool._collect_douyin_cookie_headers', return_value=['s_v_web_id=abc']), \
             patch('media_link_tool.urllib.request.urlopen', return_value=_FakeResp(json.dumps(fake_payload).encode('utf-8'))):
            res = probe_url(channel_url)

        self.assertTrue(res['success'])
        self.assertTrue(res['is_channel'])
        self.assertEqual(len(res['videos']), 1)
        self.assertEqual(res['videos'][0]['stream_url'], 'https://v3.douyinvod.com/high.mp4')
        self.assertEqual(res['videos'][0]['duration'], 12.5)

    def test_probe_douyin_channel_missing_cookies(self):
        from unittest.mock import patch
        channel_url = 'https://www.douyin.com/user/MS4wLjABAAAAonCqxl'
        with patch('media_link_tool._collect_douyin_cookie_headers', return_value=[]):
            res = probe_url(channel_url)
        self.assertFalse(res['success'])
        self.assertIn('scripts/download-douyin.js', res['error'])


if __name__ == '__main__':
    unittest.main()
