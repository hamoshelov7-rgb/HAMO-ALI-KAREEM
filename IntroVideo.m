#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

@interface IntroOverlayViewController : UIViewController
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@end

@implementation IntroOverlayViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.playerLayer) {
        self.playerLayer.frame = self.view.bounds;
    }
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}
@end

static UIWindow *gIntroWindow = nil;
static AVPlayer *gIntroPlayer = nil;
static AVPlayerLayer *gIntroPlayerLayer = nil;
static id gEndObserver = nil;
static NSTimer *gKeepPlayingTimer = nil;
static BOOL gIsPlayingIntro = NO;
static BOOL gIsFadingOut = NO;
static BOOL gShouldPlayOnActive = YES;

static void CleanupIntroOverlay(void) {
    if (gKeepPlayingTimer) {
        [gKeepPlayingTimer invalidate];
        gKeepPlayingTimer = nil;
    }
    if (gEndObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:gEndObserver];
        gEndObserver = nil;
    }
    if (gIntroPlayer) {
        [gIntroPlayer pause];
        gIntroPlayer = nil;
    }
    if (gIntroPlayerLayer) {
        [gIntroPlayerLayer removeFromSuperlayer];
        gIntroPlayerLayer = nil;
    }
    if (gIntroWindow) {
        gIntroWindow.hidden = YES;
        gIntroWindow = nil;
    }
    gIsPlayingIntro = NO;
    gIsFadingOut = NO;
}

static void FadeOutAndCleanupIntro(void) {
    if (gIsFadingOut) {
        return;
    }
    gIsFadingOut = YES;

    if (gKeepPlayingTimer) {
        [gKeepPlayingTimer invalidate];
        gKeepPlayingTimer = nil;
    }
    if (!gIntroWindow) {
        CleanupIntroOverlay();
        return;
    }

    // تأثير Fade Out فقط بعد انتهاء الفيديو بالكامل
    [UIView animateWithDuration:0.6
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        gIntroWindow.alpha = 0.0;
    }
                     completion:^(BOOL finished) {
        CleanupIntroOverlay();
    }];
}

static UIWindowScene *FindActiveWindowScene(void) API_AVAILABLE(ios(13.0)) {
    UIWindowScene *fallbackScene = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (!fallbackScene) {
                fallbackScene = ws;
            }
            if (ws.activationState == UISceneActivationStateForegroundActive ||
                ws.activationState == UISceneActivationStateForegroundInactive) {
                return ws;
            }
        }
    }
    return fallbackScene;
}

static void PlayIntroVideoWithRetry(NSInteger attempt) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gIsPlayingIntro) {
            return;
        }

        NSURL *videoURL = [[NSBundle mainBundle] URLForResource:@"intro" withExtension:@"mp4"];
        if (!videoURL) {
            return;
        }

        UIWindow *window = nil;
        if (@available(iOS 13.0, *)) {
            UIWindowScene *ws = FindActiveWindowScene();
            if (!ws) {
                // انتظار جاهزية الـ WindowScene عند الإقلاع
                if (attempt < 15) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        PlayIntroVideoWithRetry(attempt + 1);
                    });
                }
                return;
            }
            window = [[UIWindow alloc] initWithWindowScene:ws];
            window.frame = ws.coordinateSpace.bounds;
        } else {
            window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        }

        gIsPlayingIntro = YES;
        gIsFadingOut = NO;

        NSError *audioError = nil;
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback
                                         withOptions:AVAudioSessionCategoryOptionMixWithOthers
                                               error:&audioError];
        [[AVAudioSession sharedInstance] setActive:YES error:&audioError];

        window.backgroundColor = [UIColor blackColor];
        window.windowLevel = UIWindowLevelAlert + 100.0;
        window.userInteractionEnabled = YES;
        window.alpha = 1.0; // يظهر فوراً بدون Fade In

        IntroOverlayViewController *vc = [[IntroOverlayViewController alloc] init];
        window.rootViewController = vc;
        gIntroWindow = window;

        AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:videoURL];
        gIntroPlayer = [AVPlayer playerWithPlayerItem:playerItem];
        gIntroPlayer.actionAtItemEnd = AVPlayerActionAtItemEndNone;
        gIntroPlayer.automaticallyWaitsToMinimizeStalling = NO;

        gIntroPlayerLayer = [AVPlayerLayer playerLayerWithPlayer:gIntroPlayer];
        gIntroPlayerLayer.frame = vc.view.bounds;
        gIntroPlayerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        vc.playerLayer = gIntroPlayerLayer;
        [vc.view.layer addSublayer:gIntroPlayerLayer];

        [gIntroWindow makeKeyAndVisible];

        gEndObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                        object:playerItem
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            FadeOutAndCleanupIntro();
        }];

        // ضمان بقاء الفيديو في الواجهة وتشغيله حتى يكتمل
        gKeepPlayingTimer = [NSTimer scheduledTimerWithTimeInterval:0.15
                                                            repeats:YES
                                                              block:^(NSTimer *timer) {
            if (!gIsPlayingIntro || gIsFadingOut || !gIntroPlayer || !gIntroWindow) {
                [timer invalidate];
                return;
            }
            if (gIntroWindow.hidden || gIntroWindow.alpha < 1.0) {
                gIntroWindow.alpha = 1.0;
                [gIntroWindow makeKeyAndVisible];
            }
            if (gIntroPlayer.rate == 0.0) {
                [gIntroPlayer play];
            }
        }];

        [gIntroPlayer play];
    });
}

__attribute__((constructor))
static void InitIntroVideoDylib(void) {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

    void (^onActive)(NSNotification *) = ^(NSNotification *note) {
        if (gShouldPlayOnActive) {
            gShouldPlayOnActive = NO;
            PlayIntroVideoWithRetry(0);
        }
    };

    void (^onBackground)(NSNotification *) = ^(NSNotification *note) {
        CleanupIntroOverlay();
        gShouldPlayOnActive = YES;
    };

    [center addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:onActive];

    [center addObserverForName:UIApplicationDidEnterBackgroundNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:onBackground];

    if (@available(iOS 13.0, *)) {
        [center addObserverForName:UISceneDidActivateNotification
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:onActive];

        [center addObserverForName:UISceneDidEnterBackgroundNotification
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:onBackground];
    }
}
