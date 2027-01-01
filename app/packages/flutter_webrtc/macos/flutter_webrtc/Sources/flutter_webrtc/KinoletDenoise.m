#import "KinoletDenoise.h"

#include <string.h>

#include "kinolet_denoise.h"

@implementation KinoletDenoise

- (void)audioProcessingInitializeWithSampleRate:(size_t)sampleRateHz channels:(size_t)channels {
}

- (void)audioProcessingProcess:(RTC_OBJC_TYPE(RTCAudioBuffer) *)audioBuffer {
  if (audioBuffer.channels < 1) return;
  int frames = (int)audioBuffer.frames;
  float* first = [audioBuffer rawBufferForChannel:0];
  kinolet_denoise_process(first, frames, frames * 100);
  for (size_t c = 1; c < audioBuffer.channels; c++) {
    memcpy([audioBuffer rawBufferForChannel:c], first, frames * sizeof(float));
  }
}

- (void)audioProcessingRelease {
}

@end
