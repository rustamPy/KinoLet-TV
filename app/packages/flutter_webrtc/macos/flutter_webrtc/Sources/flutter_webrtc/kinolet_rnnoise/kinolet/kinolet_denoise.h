// Kinolet: RNNoise on the microphone, called from WebRTC's capture post-processing on every system.
#ifndef KINOLET_DENOISE_H
#define KINOLET_DENOISE_H

#ifdef __cplusplus
extern "C" {
#endif

/// Noise removal on or off. Speech detection runs either way (it drives film ducking).
void kinolet_denoise_set_enabled(int enabled);
int kinolet_denoise_enabled(void);

/// GTCRN for the voice band with "strong" removal (on by default; see kinolet_gtcrn.h).
void kinolet_denoise_set_gtcrn(int on);

/// The voice gate (on by default; off for tests that measure noise removal alone).
void kinolet_denoise_set_gate(int on);

/// Bypass: RNNoise doesn't run at all (no noise removal, no speech detection, no voice gate:
/// the mic as it is; voice reads -1).
void kinolet_denoise_set_bypass(int bypass);

/// Held voice over the last 0.5 s, 0..1: the longest stretch RNNoise calls voice whose loudness holds
/// (1.0 = 240 ms and more). Knocks die away at once and stay near 0.
float kinolet_denoise_voice(void);

/// One 10 ms mono frame of float samples in int16 range (WebRTC's capture format), changed in
/// place: noise removed (when on) and silent while nobody speaks (the voice gate). Any of WebRTC's rates (16, 32, 48 kHz...); other frame sizes are left untouched.
void kinolet_denoise_process(float* samples, int frames, int sample_rate);

/// One 10 ms frame of the raw microphone, int16 PCM interleaved (1 or 2 channels), changed in place:
/// the film taken out before the platform's own processing (Android: its gain control and echo
/// canceller made the film canceller take nothing, 20.12). Once called, kinolet_denoise_process leaves
/// the film out (the speaker echo stays there).
/// Test builds: the next [seconds] of the call written to [dir] as kinolet-<point>-<rate>.pcm (int16
/// mono): 0 the raw microphone, 1 the film taken out, 2 after the platform's processing, 3 sent.
void kinolet_denoise_dump(const char* dir, int seconds);

void kinolet_denoise_early(short* pcm, int frames, int channels, int sample_rate);

#ifdef __cplusplus
}
#endif

#endif
