from __future__ import annotations

import asyncio
import base64
import itertools
import math
import time
from collections import deque
from collections.abc import AsyncIterator
import os
import re
from dataclasses import replace

from .asr import AppleSpeechBackend, ASRBackend, MLXWhisperBackend, SenseVoiceBackend, ServiceASRBackend, MockASRBackend, create_asr_backend
from .models import AudioEvent, CaptionEvent
from .speaker import (SPEAKER_HOP_MS, SPEAKER_WINDOW_MS, EmbeddingSpeakerBackend,
                      PendingSpeakerBackend, PyannoteSpeakerBackend, SpeakerBackend)
from .translation import TranslationBackend, create_translation_backend


def is_silent_pcm16(audio: bytes, threshold: float = 0.015) -> bool:
    """Return whether a PCM16 mono chunk is below the voice activity floor."""
    if not audio:
        return True
    if len(audio) < 2 or len(audio) % 2:
        return False
    samples = memoryview(audio).cast("h")
    mean_square = sum(sample * sample for sample in samples) / len(samples)
    rms = math.sqrt(mean_square) / 32768.0
    return rms < threshold


def pcm16_activity(audio: bytes, sample_rate: int) -> tuple[float, float, float]:
    """Return DC-corrected RMS, peak and active milliseconds in 20 ms frames.

    This is a conservative sound gate, not a speaker/semantic speech detector.
    Decoder confidence is checked separately so quiet speech remains usable.
    """
    if len(audio) % 2:
        raise ValueError("音频必须是完整的 PCM16 单声道采样")
    samples = memoryview(audio).cast("h")
    if not samples:
        return 0.0, 0.0, 0.0
    frame_size = max(1, sample_rate // 50)
    total_square = 0.0
    peak = 0.0
    active_samples = 0
    for offset in range(0, len(samples), frame_size):
        frame = samples[offset:offset + frame_size]
        mean = sum(frame) / len(frame)
        square = sum((sample - mean) ** 2 for sample in frame)
        frame_rms = math.sqrt(square / len(frame)) / 32768.0
        frame_peak = max(abs(sample - mean) for sample in frame) / 32768.0
        total_square += square
        peak = max(peak, frame_peak)
        if frame_rms >= 0.003 and frame_peak >= 0.006:
            active_samples += len(frame)
    return math.sqrt(total_square / len(samples)) / 32768.0, peak, active_samples / sample_rate * 1000


class AdaptiveVoiceGate:
    """Suppress a steady room bed while preserving the dominant speaker."""

    def __init__(self, history_size: int = 50) -> None:
        self._rms_history: deque[float] = deque(maxlen=history_size)
        self._peak_history: deque[float] = deque(maxlen=history_size)

    @staticmethod
    def _quantile(values: deque[float], fraction: float) -> float:
        if not values:
            return 0.001
        ordered = sorted(values)
        return ordered[min(len(ordered) - 1, round((len(ordered) - 1) * fraction))]

    def _thresholds(self) -> tuple[float, float]:
        noise_rms = self._quantile(self._rms_history, .2)
        noise_peak = self._quantile(self._peak_history, .2)
        return max(.0045, noise_rms * 2.2), max(.006, noise_peak * 1.8)

    def _frame_active(self, frame: memoryview) -> tuple[bool, float, float]:
        if not frame:
            return False, 0.0, 0.0
        mean = sum(frame) / len(frame)
        centered = [sample - mean for sample in frame]
        rms = math.sqrt(sum(sample * sample for sample in centered) / len(centered)) / 32768.0
        peak = max(abs(sample) for sample in centered) / 32768.0
        rms_floor, peak_floor = self._thresholds()
        return rms >= rms_floor and peak >= peak_floor, rms, peak

    def process(self, audio: bytes, sample_rate: int) -> tuple[float, float, float, bytes]:
        if len(audio) % 2:
            raise ValueError("音频必须是完整的 PCM16 单声道采样")
        samples = memoryview(audio).cast("h")
        if not samples:
            return 0.0, 0.0, 0.0, audio
        frame_size = max(1, sample_rate // 50)
        total_square = 0.0
        peak = 0.0
        active_samples = 0
        output = bytearray(len(audio))
        for offset in range(0, len(samples), frame_size):
            frame = samples[offset:offset + frame_size]
            active, frame_rms, frame_peak = self._frame_active(frame)
            total_square += (frame_rms * 32768.0) ** 2 * len(frame)
            peak = max(peak, frame_peak)
            if active:
                active_samples += len(frame)
                output[offset * 2:(offset + len(frame)) * 2] = frame.tobytes()
            else:
                self._rms_history.append(frame_rms)
                self._peak_history.append(frame_peak)
        rms = math.sqrt(total_square / len(samples)) / 32768.0
        return rms, peak, active_samples / sample_rate * 1000, bytes(output)

    def analyze(self, audio: bytes, sample_rate: int) -> tuple[float, float, float]:
        return self.process(audio, sample_rate)[:3]

    def filter(self, audio: bytes, sample_rate: int) -> bytes:
        return self.process(audio, sample_rate)[3]


def text_matches_language(text: str, language: str) -> bool:
    if language == "zh":
        return bool(re.search(r"[\u3400-\u9fff]", text)) or not re.search(r"[A-Za-z\u3040-\u30ff]", text)
    if language == "ja":
        return bool(re.search(r"[\u3040-\u30ff\u3400-\u9fff]", text)) or not re.search(r"[A-Za-z]", text)
    return True


def normalize_language(language: str | None) -> str:
    """Normalize decoder language labels used by SenseVoice/Whisper."""
    value = (language or "auto").strip().lower().replace("_", "-")
    if value.startswith("zh") or value in {"cmn", "zho", "chinese"}:
        return "zh"
    if value.startswith("ja") or value in {"jpn", "japanese"}:
        return "ja"
    if value.startswith("en") or value in {"eng", "english"}:
        return "en"
    return value or "auto"


class Pipeline:
    """Streaming pipeline boundary.

    The mock implementation keeps the API testable without downloading model weights.
    Real adapters should replace `process_audio` while preserving CaptionEvent semantics.
    """

    def __init__(self, source_language: str = "auto", target_language: str = "zh", mode: str | None = None, speaker_mode: str | None = None, asr_backend: ASRBackend | None = None, translator_backend: TranslationBackend | None = None, speaker_backend: EmbeddingSpeakerBackend | None = None, translate_inline: bool = True, language_pair: str | None = None) -> None:
        self.translate_inline = translate_inline
        self.source_language = source_language
        self.target_language = target_language
        if language_pair not in (None, "zh-ja", "zh-en", "en-ja"):
            raise ValueError("请选择中日、中英或英日会议语言。")
        self.language_pair = language_pair
        self.mode = mode or os.getenv("MEETING_INTERPRETER_MODE", "mock")
        self._sequence = itertools.count(1)
        self._paragraph_sequence = itertools.count(1)
        self._paragraph_ids: dict[str, str] = {}
        self._clock_ms = 0
        self._buffers: dict[str, bytearray] = {}
        self._audio_ms: dict[str, int] = {}
        self._audio_samples: dict[str, int] = {}
        self._buffer_start_ms: dict[str, int] = {}
        self._committed_until_ms: dict[str, int] = {}
        self._decoded_boundary_ms: dict[str, int] = {}
        self._decoded_has_timestamps: dict[str, bool] = {}
        self._speaker_ids: dict[str, str] = {}
        self._last_speaker_probe_ms: dict[str, int] = {}
        self._speaker_buffers: dict[str, bytearray] = {}
        self._next_speaker_probe: dict[str, int] = {}
        self._speaker_voice_ms: dict[str, float] = {}
        self._voice_gates: dict[str, AdaptiveVoiceGate] = {}
        self._last_events: dict[str, AudioEvent] = {}
        self._latest_caption: dict[str, CaptionEvent] = {}
        self._manual_speaker_number = 1
        self._manual_label = "SPEAKER_PENDING"
        self._last_infer_ms: dict[str, int] = {}
        self._last_text: dict[str, str] = {}
        self._context_text: dict[str, str] = {}
        self._paragraph_text: dict[str, str] = {}
        self._last_voice_ms: dict[str, int] = {}
        self._voice_duration_ms: dict[str, float] = {}
        self.audio_status: dict[str, object] = {"state": "silent", "rms": 0.0, "peak": 0.0, "message": "等待声音输入"}
        self._active_segment_id: dict[str, str] = {}
        self._active_start_ms: dict[str, int] = {}
        self._mock_last_audio_at: dict[str, float] = {}
        self._mock_phrase_emitted: dict[str, bool] = {}
        self.context_correction_enabled = os.getenv("MEETING_INTERPRETER_CONTEXT_CORRECTION", "1").lower() not in {"0", "false", "no"}
        if self.mode == "local":
            self.asr: ASRBackend = (asr_backend.for_language(source_language) if isinstance(asr_backend, (MLXWhisperBackend, SenseVoiceBackend, ServiceASRBackend)) else asr_backend) or create_asr_backend(source_language)
            if isinstance(self.asr, AppleSpeechBackend):
                self.asr = self.asr.for_session(source_language, language_pair)
            self.translator = translator_backend if translator_backend is not None else create_translation_backend()
            selected_speaker_mode = speaker_mode or os.getenv("MEETING_INTERPRETER_SPEAKER_MODE", "none")
            if selected_speaker_mode == "embedding":
                self.speaker: SpeakerBackend = speaker_backend.for_session() if speaker_backend else EmbeddingSpeakerBackend()
            elif selected_speaker_mode == "pyannote":
                self.speaker: SpeakerBackend = PyannoteSpeakerBackend(
                    model_name=os.getenv("MEETING_INTERPRETER_SPEAKER_MODEL", "pyannote/speaker-diarization-community-1"),
                    token=os.getenv("HF_TOKEN"),
                    device=os.getenv("MEETING_INTERPRETER_SPEAKER_DEVICE", "cpu"),
                    max_speakers=int(os.getenv("MEETING_INTERPRETER_MAX_SPEAKERS", "4")),
                )
            else:
                self.speaker = PendingSpeakerBackend()
        else:
            self.asr = MockASRBackend()
            self.translator = None
            self.speaker = PendingSpeakerBackend()

    async def process_audio(self, event: AudioEvent, defer_partial: bool = False) -> AsyncIterator[CaptionEvent]:
        # Decode now so malformed input is rejected before real model inference is added.
        try:
            raw_audio = base64.b64decode(event.audio_base64, validate=True)
        except ValueError as exc:
            raise ValueError("audio_base64 is not valid base64") from exc

        if self.mode == "local":
            async for yield_event in self._process_local(event, raw_audio, defer_partial):
                yield yield_event
            return

        if is_silent_pcm16(raw_audio, threshold=0.015):
            return

        # Mock mode is only a transport/demo fallback. Treat a continuous stream
        # of chunks as one utterance so microphone noise cannot create an endless
        # list of identical demo captions. A new caption is allowed after an
        # actual pause in the incoming audio.
        now = time.monotonic()
        last_audio_at = self._mock_last_audio_at.get(event.session_id)
        if last_audio_at is not None and now - last_audio_at >= 1.2:
            self._mock_phrase_emitted[event.session_id] = False
        self._mock_last_audio_at[event.session_id] = now
        if self._mock_phrase_emitted.get(event.session_id, False):
            return
        self._mock_phrase_emitted[event.session_id] = True

        # This delay simulates a small streaming chunk and keeps the demo responsive.
        await asyncio.sleep(0.03)
        segment = next(self._sequence)
        start_ms = self._clock_ms
        self._clock_ms += 900
        yield CaptionEvent(
            session_id=event.session_id,
            segment_id=f"seg-{segment:06d}",
            speaker_id=f"SPEAKER_{(segment - 1) % 2:02d}",
            source_language="ja" if segment % 2 else "en",
            target_language=self.target_language,
            original_text="これはローカル会議翻訳の演示です。" if segment % 2 else "This is a local meeting translation demo.",
            translated_text="这是本地会议翻译演示。" if segment % 2 else "这是一个本地会议翻译演示。",
            is_final=True,
            start_ms=start_ms,
            end_ms=self._clock_ms,
        )

    async def _process_local(self, event: AudioEvent, raw_audio: bytes, defer_partial: bool = False) -> AsyncIterator[CaptionEvent]:
        if event.channels != 1:
            raise ValueError("语音识别需要单声道音频")
        gate = self._voice_gates.setdefault(event.session_id, AdaptiveVoiceGate())
        rms, peak, active_ms, filtered_audio = gate.process(raw_audio, event.sample_rate)
        self.audio_status = {"state": "sound" if active_ms else "silent", "rms": round(rms, 5), "peak": round(peak, 5),
                             "message": "收到声音，正在识别" if active_ms else "静音或音量较低，等待讲话"}
        session = event.session_id
        self._last_events[session] = event
        if session not in self._paragraph_ids:
            self._paragraph_ids[session] = f"turn-{next(self._paragraph_sequence):06d}"
        buffer = self._buffers.setdefault(session, bytearray())
        previous_audio_ms = self._audio_ms.get(session, 0)
        self._audio_samples[session] = self._audio_samples.get(session, 0) + len(raw_audio) // 2
        audio_ms = round(self._audio_samples[session] / event.sample_rate * 1000)
        self._audio_ms[session] = audio_ms
        previous_voice_ms = self._last_voice_ms.get(session)
        has_speaker_model = not isinstance(self.speaker, PendingSpeakerBackend)
        # A short pause starts a clean acoustic window for voice comparison.
        # Only a confirmed identity change creates a new display paragraph.
        pause_ms = 350 if has_speaker_model else 1200
        new_turn = active_ms and (previous_voice_ms is None or previous_audio_ms - previous_voice_ms >= pause_ms)
        if new_turn:
            if buffer and self._last_infer_ms.get(session, -1) < (previous_voice_ms or 0):
                async for caption in self._decode_window(event, bytes(buffer), self._buffer_start_ms[session]):
                    yield caption
            if self._last_text.get(session):
                self._context_text[session] = self._last_text[session][-240:]
            buffer.clear()
            self._buffer_start_ms[session] = previous_audio_ms
            self._committed_until_ms[session] = previous_audio_ms
            self._active_segment_id[session] = f"seg-{next(self._sequence):06d}"
            self._active_start_ms[session] = previous_audio_ms
            self._last_text[session] = ""
            self._voice_duration_ms[session] = 0
            self._last_infer_ms.pop(session, None)
            self._speaker_ids.setdefault(session, self._manual_label)
            self._speaker_buffers.pop(session, None)
            self._next_speaker_probe.pop(session, None)
            self._speaker_voice_ms[session] = 0
            self._last_speaker_probe_ms.pop(session, None)
            if previous_voice_ms is not None and hasattr(self.speaker, 'begin_turn'):
                self.speaker.begin_turn(previous_audio_ms)
        buffer.extend(filtered_audio)
        short_probes = isinstance(self.speaker, EmbeddingSpeakerBackend)
        if short_probes and (previous_voice_ms is not None or active_ms):
            async for caption in self._probe_embedding(event, filtered_audio):
                yield caption
        elif has_speaker_model and not short_probes:
            speaker_buffer = self._speaker_buffers.setdefault(session, bytearray())
            speaker_buffer.extend(filtered_audio)
            del speaker_buffer[:-event.sample_rate * 2 * 2]
            self._speaker_voice_ms[session] = self._speaker_voice_ms.get(session, 0) + active_ms
        if active_ms:
            self._last_voice_ms[session] = audio_ms
            self._voice_duration_ms[session] = self._voice_duration_ms.get(session, 0) + active_ms
        else:
            gap_ms = audio_ms - previous_voice_ms if previous_voice_ms is not None else 1200
            if previous_voice_ms is None:
                buffer.clear()
                return
            if gap_ms < 350:
                return
            if self._last_infer_ms.get(session, -1) >= previous_voice_ms:
                if gap_ms >= 1200:
                    buffer.clear()
                return

        if active_ms and has_speaker_model and not short_probes and self._speaker_voice_ms.get(session, 0) >= 800 and audio_ms - self._last_speaker_probe_ms.get(session, -1000) >= 900:
            probe_start = audio_ms - round(len(speaker_buffer) / 2 / event.sample_rate * 1000)
            identity = await self.speaker.identify(bytes(speaker_buffer), event.sample_rate, probe_start)
            self._last_speaker_probe_ms[session] = audio_ms
            async for caption in self._apply_speaker(event, identity, getattr(self.speaker, "changed_at_ms", probe_start)):
                yield caption

        # A chunk has its own identity. Once committed, its words remain in the
        # transcript while only the next chunk can be revised. Never discard
        # old audio from a rolling window and overwrite the same caption id.
        window_bytes = event.sample_rate * 2 * 8
        while len(buffer) >= window_bytes and self._voice_duration_ms.get(session, 0) >= 160:
            start_ms = self._buffer_start_ms[session]
            self._decoded_boundary_ms[session] = start_ms + 8000
            async for caption in self._decode_window(event, bytes(buffer[:window_bytes]), start_ms, commit_before_ms=start_ms + 7500):
                yield caption
            if self._last_text.get(session):
                self._context_text[session] = self._last_text[session][-240:]
            end_ms = self._decoded_boundary_ms[session]
            overlap_bytes = event.sample_rate * 2 if self._decoded_has_timestamps.get(session, False) else 0
            consumed_bytes = round((end_ms - start_ms) * event.sample_rate * 2 / 1000)
            del buffer[:consumed_bytes - overlap_bytes]
            self._buffer_start_ms[session] = end_ms - round(overlap_bytes / 2 / event.sample_rate * 1000)
            self._committed_until_ms[session] = end_ms
            self._active_segment_id[session] = f"seg-{next(self._sequence):06d}"
            self._active_start_ms[session] = end_ms
            self._last_text[session] = ""
            self._last_infer_ms[session] = end_ms
        if self._voice_duration_ms.get(session, 0) < 160 or len(buffer) < round(event.sample_rate * 2 * .6):
            return
        if defer_partial and active_ms:
            return
        last_infer_ms = self._last_infer_ms.get(session)
        if active_ms and last_infer_ms is not None and audio_ms - last_infer_ms < 600:
            return
        self._last_infer_ms[session] = audio_ms
        async for caption in self._decode_window(event, bytes(buffer), self._buffer_start_ms.get(session, previous_audio_ms)):
            yield caption
        if not active_ms and audio_ms - (previous_voice_ms or 0) >= 1200:
            buffer.clear()

    async def _probe_embedding(self, event: AudioEvent, pcm: bytes) -> AsyncIterator[CaptionEvent]:
        session, rate = event.session_id, event.sample_rate
        end = self._audio_samples[session]
        start = end - len(pcm) // 2
        window, hop = rate * SPEAKER_WINDOW_MS // 1000, rate * SPEAKER_HOP_MS // 1000
        recent = self._speaker_buffers.setdefault(session, bytearray())
        origin = start - len(recent) // 2
        recent.extend(pcm)
        probe = self._next_speaker_probe.get(session, start + window)
        while probe <= end:
            left = probe - window - origin
            clip = bytes(recent[left * 2:(left + window) * 2])
            probe += hop
            # The sound gate zeroes quiet frames. Avoid learning signatures
            # from mostly quiet windows or from the tail of a silence.
            block = rate // 50 * 2
            voiced = [any(clip[i:i + block]) for i in range(0, len(clip), block)]
            if sum(voiced) < len(voiced) * .55 or sum(voiced[-10:]) < 3:
                continue
            at_ms = round((origin + left) * 1000 / rate)
            identity = await self.speaker.identify(clip, rate, at_ms)
            async for caption in self._apply_speaker(event, identity, self.speaker.changed_at_ms):
                yield caption
        self._next_speaker_probe[session] = probe
        del recent[:-window * 2]

    async def _apply_speaker(self, event: AudioEvent, identity: str, boundary_ms: int) -> AsyncIterator[CaptionEvent]:
        session = event.session_id
        previous = self._speaker_ids.get(session, "SPEAKER_PENDING")
        if identity == "SPEAKER_PENDING" or identity == previous:
            return
        if previous != "SPEAKER_PENDING":
            buffer = self._buffers[session]
            start = self._buffer_start_ms[session]
            active_start = self._active_start_ms.get(session, start)
            # Only the current ASR segment is revisable. A rolling ASR
            # window can include audio that has already been committed.
            split_ms = max(start, active_start, min(self._audio_ms[session], boundary_ms))
            split_bytes = min(len(buffer), round((split_ms - start) * event.sample_rate / 1000) * 2)
            if split_bytes and split_ms > active_start:
                async for caption in self._decode_window(event, bytes(buffer[:split_bytes]), start):
                    yield caption
            del buffer[:split_bytes]
            self._buffer_start_ms[session] = split_ms
            self._committed_until_ms[session] = split_ms
            if split_ms > active_start:
                self._active_segment_id[session] = f"seg-{next(self._sequence):06d}"
            self._active_start_ms[session] = split_ms
            self._paragraph_ids[session] = f"turn-{next(self._paragraph_sequence):06d}"
            self._paragraph_text.pop(session, None)
            self._context_text.pop(session, None)
        self._speaker_ids[session] = identity
        self._last_text[session] = ""
        self._last_infer_ms.pop(session, None)

    async def _decode_window(self, event: AudioEvent, window: bytes, start_ms: int, commit_before_ms: int | None = None) -> AsyncIterator[CaptionEvent]:
        context = self._context_text.get(event.session_id, "")
        if hasattr(self.asr, "set_context"):
            self.asr.set_context(context)
        result = await self.asr.transcribe(window, event.sample_rate, start_ms)
        self._decoded_has_timestamps[event.session_id] = bool(result and result.words)
        if result is None:
            self.audio_status.update(state="rejected", message=getattr(self.asr, "last_message", "") or "未识别到可靠语音，请检查输入设备或靠近麦克风")
            return
        result_language = normalize_language(result.language)
        target_language = self.target_language
        if self.language_pair:
            pair = self.language_pair.split("-")
            if result_language not in pair:
                self.audio_status.update(state="rejected", message="识别语言不属于所选会议语言，请检查音频输入或会议语言设置")
                return
            target_language = pair[1] if result_language == pair[0] else pair[0]
        if self.source_language != "auto" and (result_language != self.source_language or not text_matches_language(result.text, self.source_language)):
            language = {"zh": "中文", "ja": "日语", "en": "英语"}.get(self.source_language, self.source_language)
            self.audio_status.update(state="rejected", message=f"已忽略与锁定{language}不符的识别内容，请检查音频输入；多语混说可选自动识别")
            return
        cutoff = self._committed_until_ms.get(event.session_id, 0)
        if result.words and (start_ms < cutoff or commit_before_ms is not None):
            words = [word for word in result.words if (word.start_ms + word.end_ms) / 2 >= cutoff
                     and (commit_before_ms is None or word.end_ms <= commit_before_ms)]
            text = "".join(word.text for word in words).strip()
            if not text:
                return
            result = replace(result, text=text)
            if commit_before_ms is not None and words[-1].end_ms - start_ms >= 1200:
                # Commit at a completed word, leaving the final half-second
                # revisable so words cut by the audio boundary aren't doubled.
                boundary = words[-1].end_ms
                self._decoded_boundary_ms[event.session_id] = boundary
                result = replace(result, end_ms=boundary)
        if result.language in {"zh", "ja"}:
            # CTC subword boundaries are not spaces in Chinese/Japanese prose.
            # Clean display/translation after applying word timestamps.
            result = replace(result, text=re.sub(r"(?<=[0-9\u3040-\u30ff\u3400-\u9fff])\s+(?=[0-9\u3040-\u30ff\u3400-\u9fff])", "", result.text))
        result = replace(result, language=result_language)
        stable = commit_before_ms is not None
        correct_source = getattr(self.translator, "correct_source", None)
        # The live worker publishes ASR immediately; an extra serial LLM pass
        # would contend with translation and spend the same capture deadline.
        # ASR context prompts still apply above; offline/inline correction stays.
        if stable and self.context_correction_enabled and correct_source is not None and result.text and self.translate_inline:
            try:
                corrected = await correct_source(
                    result.text,
                    self._paragraph_text.get(event.session_id, self._context_text.get(event.session_id, "")),
                    result.language,
                )
                if corrected:
                    result = replace(result, text=corrected)
            except Exception:
                # Recognition and translation remain usable when the optional
                # semantic correction request is unavailable or times out.
                pass
        speaker_id = self._speaker_ids.get(event.session_id, "SPEAKER_PENDING")
        if result.text == self._last_text.get(event.session_id):
            previous = self._latest_caption.get(event.session_id)
            if (previous and previous.segment_id == self._active_segment_id[event.session_id]
                    and previous.speaker_id == speaker_id and previous.source_language == result.language
                    and previous.target_language == target_language):
                updated = previous.model_copy(update={"end_ms": result.end_ms})
                self._latest_caption[event.session_id] = updated
                yield updated
                return
        self._last_text[event.session_id] = result.text
        self._paragraph_text[event.session_id] = (self._paragraph_text.get(event.session_id, "") + " " + result.text).strip()[-600:]
        translated_text = result.text if self.translator is None or result.language == target_language else ""
        caption = CaptionEvent(
            session_id=event.session_id,
            segment_id=self._active_segment_id[event.session_id],
            speaker_id=speaker_id,
            paragraph_id=self._paragraph_ids.get(event.session_id),
            source_language=result.language,
            target_language=target_language,
            language_pair=self.language_pair,
            original_text=result.text,
            translated_text=translated_text,
            is_final=bool(translated_text),
            start_ms=self._active_start_ms.get(event.session_id, result.start_ms),
            end_ms=result.end_ms,
        )
        # Emit the recognized source text immediately. This keeps the live
        # transcript responsive while a cold Ollama model is loading.
        self._latest_caption[event.session_id] = caption
        yield caption
        if self.translate_inline and not translated_text and self.translator is not None:
            translated_text = await self.translator.translate(result.text, result.language, target_language)
            caption = caption.model_copy(update={"translated_text": translated_text, "is_final": True})
            self._latest_caption[event.session_id] = caption
            yield caption

    async def flush_audio(self) -> AsyncIterator[CaptionEvent]:
        """Finish short trailing audio on stop, without waiting for another packet."""
        for session, event in self._last_events.items():
            buffer = self._buffers.get(session, bytearray())
            if buffer and self._voice_duration_ms.get(session, 0) >= 160:
                async for caption in self._decode_window(event, bytes(buffer), self._buffer_start_ms.get(session, 0)):
                    yield caption

    def discard_audio(self, event: AudioEvent, samples: int = 0) -> None:
        """Start a fresh decode window after expired audio, keeping its clock gap."""
        session = event.session_id
        self._audio_samples[session] = self._audio_samples.get(session, 0) + samples
        boundary = round(self._audio_samples[session] * 1000 / event.sample_rate)
        self._audio_ms[session] = boundary
        self._buffers.pop(session, None)
        self._speaker_buffers.pop(session, None)
        self._next_speaker_probe.pop(session, None)
        self._speaker_voice_ms.pop(session, None)
        self._last_speaker_probe_ms.pop(session, None)
        if hasattr(self.speaker, 'begin_turn'):
            self.speaker.begin_turn(boundary)
        for state in (self._last_voice_ms, self._last_infer_ms, self._active_segment_id,
                      self._last_text, self._latest_caption, self._voice_duration_ms,
                      self._context_text, self._paragraph_text):
            state.pop(session, None)
        self._buffer_start_ms[session] = boundary
        self._committed_until_ms[session] = boundary
        self._active_start_ms[session] = boundary

    def set_source_language(self, language: str) -> None:
        """Apply only between decode jobs; preserve the active speech paragraph."""
        self.source_language = language
        if hasattr(self.asr, 'for_language'):
            self.asr = self.asr.for_language(language)
        if self.language_pair:
            pair = self.language_pair.split('-')
            self.target_language = pair[1] if language == 'auto' else next(item for item in pair if item != language)
        self._last_infer_ms.clear()
        self._last_text.clear()
        self._context_text.clear()

    async def change_speaker(self) -> AsyncIterator[CaptionEvent]:
        """Manual boundary: finish the current audio, then start a fresh paragraph."""
        async for caption in self.flush_audio():
            yield caption
        self.mark_speaker_change()

    def mark_speaker_change(self) -> None:
        """Keep a manual boundary even when expired inference is still busy."""
        self._manual_speaker_number += 1
        for session in self._last_events:
            buffer = self._buffers.get(session, bytearray())
            buffer.clear()
            self._speaker_buffers.pop(session, None)
            self._next_speaker_probe.pop(session, None)
            self._speaker_voice_ms.pop(session, None)
            self._last_voice_ms.pop(session, None)
            self._speaker_ids[session] = f"MANUAL_{self._manual_speaker_number}"
            self._paragraph_ids[session] = f"turn-{next(self._paragraph_sequence):06d}"
        self._manual_label = f"MANUAL_{self._manual_speaker_number}"
        self.speaker = PendingSpeakerBackend()
