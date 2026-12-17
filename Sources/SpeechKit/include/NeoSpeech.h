#pragma once
#include <stdint.h>

typedef struct NeoDecoder NeoDecoder;
NeoDecoder *neo_open(const char *model, const char *tokens, const char *detector, const char *language);
void neo_feed(NeoDecoder *decoder, const float *pcm, int32_t count, int32_t limit);
void neo_flush(NeoDecoder *decoder);
// Text and language are borrowed from the decoder until the next call or close.
int neo_read(NeoDecoder *decoder, int64_t *start, int32_t *length, const char **text, const char **language);
void neo_close(NeoDecoder *decoder);
