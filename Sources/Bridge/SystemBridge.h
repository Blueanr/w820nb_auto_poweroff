//
//  SystemBridge.h
//  W820NBPowerOff
//
//  Dynamic runtime bridge for iOS 15 TrollStore capabilities:
//  1. MediaRemote.framework (system-wide Now Playing playback state & metadata)
//  2. BackBoardServices.framework (BKSProcessAssertion for zero-audio background keep-alive)
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MRPlaybackStateBlock)(BOOL isPlaying, NSString * _Nullable nowPlayingTitle, NSString * _Nullable nowPlayingArtist);

@interface SystemBridge : NSObject

+ (instancetype)shared NS_SWIFT_NAME(shared());

/// Starts observing MediaRemote system-wide playback notifications on main queue.
- (void)startMediaRemoteMonitoringWithHandler:(MRPlaybackStateBlock)handler NS_SWIFT_NAME(startMediaRemoteMonitoring(handler:));

/// Explicitly queries MediaRemote for current system playback state and track title/artist.
- (void)queryMediaRemoteState:(MRPlaybackStateBlock)completion NS_SWIFT_NAME(queryMediaRemoteState(completion:));

/// Acquires or renews a BKSProcessAssertion (unlocked by com.apple.multitasking.unlimitedassertions via TrollStore).
/// Returns YES if the assertion class is available and acquisition was requested.
- (BOOL)acquireUnlimitedBackgroundAssertionWithName:(NSString *)name completion:(void (^ _Nullable)(BOOL acquired))completion NS_SWIFT_NAME(acquireUnlimitedBackgroundAssertion(withName:completion:));

/// Releases any active BKSProcessAssertion.
- (void)invalidateBackgroundAssertion NS_SWIFT_NAME(invalidateBackgroundAssertion());

/// Whether a BKSProcessAssertion is currently active and valid.
@property (nonatomic, readonly) BOOL hasActiveAssertion;

/// Whether MediaRemote.framework was loaded successfully.
@property (nonatomic, readonly) BOOL isMediaRemoteAvailable;

@end

NS_ASSUME_NONNULL_END
