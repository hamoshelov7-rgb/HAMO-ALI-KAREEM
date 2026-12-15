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
}

static void FadeOutAndCleanupIntro(void) {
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

static UIWindow *CreateOverlayWindow(void) {
    UIWindow *window = nil;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *fallbackScene = nil;
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                if (!fallbackScene) {
                    fallbackScene = ws;
                }
                if (ws.activationState == UISceneActivationStateForegroundActive ||
                    ws.activationState == UISceneActivationStateForegroundInactive) {
                    window = [[UIWindow alloc] initWithWindowScene:ws];
                    break;
                }
            }
        }
        if (!window && fallbackScene) {
            window = [[UIWindow alloc] initWithWindowScene:fallbackScene];
        }
    }
    if (!window) {
        window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }

    window.frame = [UIScreen mainScreen].bounds;
    window.backgroundColor = [UIColor blackColor];
    window.windowLevel = 100000.0; // فوق كل نوافذ التطبيق
    window.userInteractionEnabled = YES;
    window.alpha = 1.0; // بدون Fade In (يظهر فوراً)

    IntroOverlayViewController *rootVC = [[IntroOverlayViewController alloc] init];
    window.rootViewController = rootVC;
    return window;
}

static void PlayIntroVideo(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gIsPlayingIntro) {
            return;
        }

        NSURL *videoURL = [[NSBundle mainBundle] URLForResource:@"intro" withExtension:@"mp4"];
        if (!videoURL) {
            return;
        }

        gIsPlayingIntro = YES;

        NSError *audioError = nil;
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback
                                         withOptions:AVAudioSessionCategoryOptionMixWithOthers
                                               error:&audioError];
        [[AVAudioSession sharedInstance] setActive:YES error:&audioError];

        gIntroWindow = CreateOverlayWindow();
        IntroOverlayViewController *vc = (IntroOverlayViewController *)gIntroWindow.rootViewController;

        AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:videoURL];
        gIntroPlayer = [AVPlayer playerWithPlayerItem:playerItem];
        gIntroPlayer.actionAtItemEnd = AVPlayerActionAtItemEndNone;
        gIntroPlayer.automaticallyWaitsToMinimizeStalling = NO;

        gIntroPlayerLayer = [AVPlayerLayer playerLayerWithPlayer:gIntroPlayer];
        gIntroPlayerLayer.frame = vc.view.bounds;
        gIntroPlayerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        vc.playerLayer = gIntroPlayerLayer;
        [vc.view.layer addSublayer:gIntroPlayerLayer];

        // إظهار النافذة بدون سرقة الـ KeyWindow من التطبيق
        gIntroWindow.hidden = NO;

        gEndObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                        object:playerItem
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            FadeOutAndCleanupIntro();
        }];

        // ضمان استمرار التشغيل إذا حاول التطبيق إيقاف الصوت عند الإقلاع
        gKeepPlayingTimer = [NSTimer scheduledTimerWithTimeInterval:0.1
                                                            repeats:YES
                                                              block:^(NSTimer *timer) {
            if (!gIsPlayingIntro || !gIntroPlayer) {
                [timer invalidate];
                return;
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

    // عند فتح التطبيق أو الرجوع إليه بعد الخروج
    [center addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        if (gShouldPlayOnActive) {
            gShouldPlayOnActive = NO;
            PlayIntroVideo();
        }
    }];

    // عند الخروج من التطبيق للخلفية، نجهّز التشغيل للمرة القادمة
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        CleanupIntroOverlay();
        gShouldPlayOnActive = YES;
    }];
}
