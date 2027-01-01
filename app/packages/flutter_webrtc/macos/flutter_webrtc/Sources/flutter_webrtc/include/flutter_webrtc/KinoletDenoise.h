#import <Foundation/Foundation.h>
#import "AudioProcessingAdapter.h"

/// Kinolet: RNNoise on the microphone (capture post-processing), plus speech detection.
@interface KinoletDenoise : NSObject <ExternalAudioProcessingDelegate>
@end
