//
//  SystemBridge.m
//  W820NBPowerOff
//

#import "SystemBridge.h"
#import <UIKit/UIKit.h>
#include <dlfcn.h>

// Typedefs for MediaRemote C functions resolved via dlsym
typedef void (*MRMediaRemoteRegisterForNowPlayingNotificationsFn)(dispatch_queue_t queue);
typedef void (*MRMediaRemoteGetNowPlayingApplicationIsPlayingFn)(dispatch_queue_t queue, void (^block)(Boolean isPlaying));
typedef void (*MRMediaRemoteGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^block)(CFDictionaryRef _Nullable info));

// Private protocol matching BackBoardServices' BKSProcessAssertion selector signature for ARC safety
@protocol W820BKSAssertionProtocol <NSObject>
- (instancetype)initWithPID:(pid_t)pid
                      flags:(unsigned int)flags
                     reason:(unsigned int)reason
                       name:(NSString *)name
                withHandler:(void (^)(BOOL valid))handler;
- (BOOL)acquire;
- (void)invalidate;
@end

@interface SystemBridge ()
@property (nonatomic, assign) void *mediaRemoteHandle;
@property (nonatomic, assign) MRMediaRemoteRegisterForNowPlayingNotificationsFn registerNotificationsFn;
@property (nonatomic, assign) MRMediaRemoteGetNowPlayingApplicationIsPlayingFn getIsPlayingFn;
@property (nonatomic, assign) MRMediaRemoteGetNowPlayingInfoFn getInfoFn;
@property (nonatomic, copy, nullable) MRPlaybackStateBlock updateHandler;
@property (nonatomic, strong, nullable) id<W820BKSAssertionProtocol> processAssertion;
@property (nonatomic, assign, readwrite) BOOL hasActiveAssertion;
@property (nonatomic, assign, readwrite) BOOL isMediaRemoteAvailable;
@end

@implementation SystemBridge

+ (instancetype)shared {
    static SystemBridge *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SystemBridge alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self loadPrivateFrameworks];
    }
    return self;
}

- (void)loadPrivateFrameworks {
    // 1. Load MediaRemote.framework from dyld shared cache
    _mediaRemoteHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (_mediaRemoteHandle != NULL) {
        _registerNotificationsFn = (MRMediaRemoteRegisterForNowPlayingNotificationsFn)dlsym(_mediaRemoteHandle, "MRMediaRemoteRegisterForNowPlayingNotifications");
        _getIsPlayingFn = (MRMediaRemoteGetNowPlayingApplicationIsPlayingFn)dlsym(_mediaRemoteHandle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        _getInfoFn = (MRMediaRemoteGetNowPlayingInfoFn)dlsym(_mediaRemoteHandle, "MRMediaRemoteGetNowPlayingInfo");
        _isMediaRemoteAvailable = (_getIsPlayingFn != NULL);
    }

    // 2. Load BackBoardServices.framework for BKSProcessAssertion
    dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices", RTLD_LAZY);
}

- (NSString *)resolveNotificationSymbol:(const char *)symbolName fallback:(NSString *)fallback {
    if (_mediaRemoteHandle != NULL) {
        CFStringRef *symPtr = (CFStringRef *)dlsym(_mediaRemoteHandle, symbolName);
        if (symPtr != NULL && *symPtr != NULL) {
            return (__bridge NSString *)(*symPtr);
        }
    }
    return fallback;
}

- (void)startMediaRemoteMonitoringWithHandler:(MRPlaybackStateBlock)handler {
    self.updateHandler = handler;
    if (!_isMediaRemoteAvailable) {
        return;
    }

    if (_registerNotificationsFn != NULL) {
        _registerNotificationsFn(dispatch_get_main_queue());
    }

    NSString *playingChangedNotif = [self resolveNotificationSymbol:"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"
                                                           fallback:@"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"];
    NSString *infoChangedNotif = [self resolveNotificationSymbol:"kMRMediaRemoteNowPlayingInfoDidChangeNotification"
                                                        fallback:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification"];
    NSString *appChangedNotif = [self resolveNotificationSymbol:"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"
                                                       fallback:@"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc removeObserver:self name:playingChangedNotif object:nil];
    [nc removeObserver:self name:infoChangedNotif object:nil];
    [nc removeObserver:self name:appChangedNotif object:nil];

    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:playingChangedNotif object:nil];
    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:infoChangedNotif object:nil];
    [nc addObserver:self selector:@selector(handleMediaRemoteNotification:) name:appChangedNotif object:nil];

    [self refreshAndEmitMediaRemoteState];
}

- (void)handleMediaRemoteNotification:(NSNotification *)note {
    [self refreshAndEmitMediaRemoteState];
}

- (void)refreshAndEmitMediaRemoteState {
    __weak typeof(self) weakSelf = self;
    [self queryMediaRemoteState:^(BOOL isPlaying, NSString * _Nullable title, NSString * _Nullable artist) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && strongSelf.updateHandler) {
            strongSelf.updateHandler(isPlaying, title, artist);
        }
    }];
}

- (void)queryMediaRemoteState:(MRPlaybackStateBlock)completion {
    if (!_isMediaRemoteAvailable || _getIsPlayingFn == NULL) {
        completion(NO, nil, nil);
        return;
    }

    MRMediaRemoteGetNowPlayingInfoFn infoFn = _getInfoFn;
    _getIsPlayingFn(dispatch_get_main_queue(), ^(Boolean isPlaying) {
        BOOL playing = (isPlaying != 0);
        if (infoFn != NULL && playing) {
            infoFn(dispatch_get_main_queue(), ^(CFDictionaryRef _Nullable infoRef) {
                NSString *title = nil;
                NSString *artist = nil;
                if (infoRef != NULL) {
                    NSDictionary *dict = (__bridge NSDictionary *)infoRef;
                    id rawTitle = dict[@"kMRMediaRemoteNowPlayingInfoTitle"];
                    id rawArtist = dict[@"kMRMediaRemoteNowPlayingInfoArtist"];
                    if ([rawTitle isKindOfClass:[NSString class]] && [(NSString *)rawTitle length] > 0) {
                        title = (NSString *)rawTitle;
                    }
                    if ([rawArtist isKindOfClass:[NSString class]] && [(NSString *)rawArtist length] > 0) {
                        artist = (NSString *)rawArtist;
                    }
                }
                completion(playing, title, artist);
            });
        } else {
            completion(playing, nil, nil);
        }
    });
}

- (BOOL)acquireUnlimitedBackgroundAssertionWithName:(NSString *)name completion:(void (^ _Nullable)(BOOL acquired))completion {
    [self invalidateBackgroundAssertion];

    Class assertionCls = NSClassFromString(@"BKSProcessAssertion");
    if (assertionCls == nil) {
        if (completion) completion(NO);
        return NO;
    }

    // Flags: PreventSuspend (1 << 0) | AllowIdleSleep (1 << 2) | PreventThrottleDownCPU (1 << 1) = 0x07
    // Reason: 10000 = kProcessAssertionReasonUnlimited (requires com.apple.multitasking.unlimitedassertions via TrollStore)
    // Fallback reason: 5 = Bluetooth / 4 = FinishTask
    pid_t pid = getpid();
    unsigned int flags = 0x07;
    __weak typeof(self) weakSelf = self;

    @try {
        id<W820BKSAssertionProtocol> rawAlloc = (id<W820BKSAssertionProtocol>)[assertionCls alloc];
        id<W820BKSAssertionProtocol> instance = [rawAlloc initWithPID:pid
                                                                flags:flags
                                                               reason:10000
                                                                 name:name
                                                          withHandler:^(BOOL valid) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                if (valid) {
                    strongSelf.hasActiveAssertion = YES;
                    if (completion) completion(YES);
                } else {
                    // Fallback to Bluetooth reason (5) if Unlimited (10000) was rejected (e.g. non-TrollStore install)
                    [strongSelf acquireFallbackBluetoothAssertionWithName:name completion:completion];
                }
            });
        }];

        if (instance != nil) {
            self.processAssertion = instance;
            if ([instance respondsToSelector:@selector(acquire)]) {
                [instance acquire];
            }
            return YES;
        }
    } @catch (NSException *exception) {
        self.hasActiveAssertion = NO;
    }

    if (completion) completion(NO);
    return NO;
}

- (void)acquireFallbackBluetoothAssertionWithName:(NSString *)name completion:(void (^ _Nullable)(BOOL acquired))completion {
    Class assertionCls = NSClassFromString(@"BKSProcessAssertion");
    if (assertionCls == nil) {
        if (completion) completion(NO);
        return;
    }

    __weak typeof(self) weakSelf = self;
    @try {
        id<W820BKSAssertionProtocol> rawAlloc = (id<W820BKSAssertionProtocol>)[assertionCls alloc];
        id<W820BKSAssertionProtocol> fallbackInstance = [rawAlloc initWithPID:getpid()
                                                                        flags:0x05
                                                                       reason:5
                                                                         name:[name stringByAppendingString:@".bt"]
                                                                  withHandler:^(BOOL valid) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (strongSelf) {
                    strongSelf.hasActiveAssertion = valid;
                }
                if (completion) completion(valid);
            });
        }];
        if (fallbackInstance != nil) {
            self.processAssertion = fallbackInstance;
            if ([fallbackInstance respondsToSelector:@selector(acquire)]) {
                [fallbackInstance acquire];
            }
            return;
        }
    } @catch (NSException *exception) {
        self.hasActiveAssertion = NO;
    }
    if (completion) completion(NO);
}

- (void)invalidateBackgroundAssertion {
    if (self.processAssertion != nil) {
        @try {
            if ([self.processAssertion respondsToSelector:@selector(invalidate)]) {
                [self.processAssertion invalidate];
            }
        } @catch (NSException *exception) {
            // Ignore
        }
        self.processAssertion = nil;
    }
    self.hasActiveAssertion = NO;
}

@end
