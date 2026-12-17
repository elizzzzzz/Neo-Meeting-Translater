#include "NeoSpeech.h"
#include <sherpa-onnx/c-api/c-api.h>
#include <stdlib.h>

struct NeoDecoder {
    const SherpaOnnxOfflineRecognizer *asr;
    const SherpaOnnxVoiceActivityDetector *vad;
    const SherpaOnnxOfflineRecognizerResult *last;
    int32_t speaking;
};

NeoDecoder *neo_open(const char *model, const char *tokens, const char *detector, const char *language) {
    NeoDecoder *d = calloc(1, sizeof(*d));
    if (!d) return NULL;
    SherpaOnnxOfflineRecognizerConfig config = {0};
    config.feat_config.sample_rate = 16000;
    config.feat_config.feature_dim = 80;
    config.model_config.tokens = tokens;
    config.model_config.sense_voice.model = model;
    config.model_config.sense_voice.language = language;
    config.model_config.sense_voice.use_itn = 1;
    config.model_config.num_threads = 3;
    config.model_config.provider = "cpu";
    config.decoding_method = "greedy_search";
    d->asr = SherpaOnnxCreateOfflineRecognizer(&config);
    SherpaOnnxVadModelConfig activity = {0};
    activity.sample_rate = 16000;
    activity.num_threads = 1;
    activity.provider = "cpu";
    activity.silero_vad.model = detector;
    activity.silero_vad.threshold = 0.45f;
    activity.silero_vad.min_speech_duration = 0.18f;
    activity.silero_vad.min_silence_duration = 0.32f;
    activity.silero_vad.max_speech_duration = 4.5f;
    activity.silero_vad.window_size = 512;
    d->vad = SherpaOnnxCreateVoiceActivityDetector(&activity, 30);
    if (d->asr && d->vad) return d;
    neo_close(d);
    return NULL;
}

void neo_flush(NeoDecoder *d) {
    SherpaOnnxVoiceActivityDetectorFlush(d->vad);
    d->speaking = 0;
}

void neo_feed(NeoDecoder *d, const float *pcm, int32_t count, int32_t limit) {
    for (int32_t offset = 0; offset < count; offset += 512) {
        int32_t n = count - offset < 512 ? count - offset : 512;
        SherpaOnnxVoiceActivityDetectorAcceptWaveform(d->vad, pcm + offset, n);
        d->speaking = SherpaOnnxVoiceActivityDetectorDetected(d->vad) ? d->speaking + n : 0;
        // Silero's soft maximum waits for a pause. Bound uninterrupted speech too.
        if (d->speaking >= limit) neo_flush(d);
    }
}

int neo_read(NeoDecoder *d, int64_t *start, int32_t *length, const char **text, const char **language) {
    if (SherpaOnnxVoiceActivityDetectorEmpty(d->vad)) return 0;
    const SherpaOnnxSpeechSegment *clip = SherpaOnnxVoiceActivityDetectorFront(d->vad);
    if (!clip) return -1;
    *start = clip->start;
    *length = clip->n;
    const SherpaOnnxOfflineStream *stream = SherpaOnnxCreateOfflineStream(d->asr);
    if (stream) SherpaOnnxAcceptWaveformOffline(stream, 16000, clip->samples, clip->n);
    SherpaOnnxDestroySpeechSegment(clip);
    SherpaOnnxVoiceActivityDetectorPop(d->vad);
    if (!stream) return -1;
    SherpaOnnxDecodeOfflineStream(d->asr, stream);
    if (d->last) SherpaOnnxDestroyOfflineRecognizerResult(d->last);
    d->last = SherpaOnnxGetOfflineStreamResult(stream);
    SherpaOnnxDestroyOfflineStream(stream);
    if (!d->last || !d->last->text) return -1;
    *text = d->last->text;
    *language = d->last->lang ? d->last->lang : "";
    return 1;
}

void neo_close(NeoDecoder *d) {
    if (!d) return;
    if (d->last) SherpaOnnxDestroyOfflineRecognizerResult(d->last);
    if (d->vad) SherpaOnnxDestroyVoiceActivityDetector(d->vad);
    if (d->asr) SherpaOnnxDestroyOfflineRecognizer(d->asr);
    free(d);
}
