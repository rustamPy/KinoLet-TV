#pragma once
#ifdef __cplusplus
extern "C" {
#endif
/* Reads the weights (some tens of ms: not on the microphone's thread). */
void kinolet_dtln_load(void);
int kinolet_dtln_ready(int rate);
/* One frame of the microphone after the canceller, of what that took out, and of the film's sound; out is
 * the voice, kinolet_dtln_delay samples late. want: 1 the network's, 0 the microphone as it is (equally late). */
void kinolet_dtln_process(const float* mic, const float* echo, const float* film, float* out, int frames, int rate, float want);
int kinolet_dtln_delay(int rate);
/* How loud the network's voice is now, dB of 16 bits. */
float kinolet_dtln_level(void);
#ifdef __cplusplus
}
#endif
