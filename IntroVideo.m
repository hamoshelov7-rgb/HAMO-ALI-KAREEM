#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

static UIWindow *gIntroWindow = nil;
static AVPlayer *gIntroPlayer = nil;
static AVPlayerLayer *gIntroPlayerLayer = nil;
static id gEndObserver = nil;
static id gFailObserver = nil;
static BOOL gIsPlayingIntro = NO;

static void CleanupIntroOverlay(void) {
    if (gEndObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:gEndObserver];
        gEndObserver = nil;
    }
    if (gFailObserver) {
        [[NSNotificationCenter defaultCenter] removeObserver:gFailObserver];
        gFailObserver = nil;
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
    if (!gIntroWindow) {
        CleanupIntroOverlay();
        return;
    }
    // تأثير Fade Out فقط عند انتهاء الفيديو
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
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] &&
                (scene.activationState == UISceneActivationStateForegroundActive ||
                 scene.activationState == UISceneActivationStateForegroundInactive)) {
                window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
                break;
            }
        }
    }
    if (!window) {
        window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }
    window.frame = [UIScreen mainScreen].bounds;
    window.backgroundColor = [UIColor blackColor];
    window.windowLevel = UIWindowLevelStatusBar + 100.0;
    window.userInteractionEnabled = YES;
    window.alpha = 1.0; // بدون Fade In (يظهر فوراً)

    UIViewController *rootVC = [[UIViewController alloc] init];
    rootVC.view.backgroundColor = [UIColor blackColor];
    window.rootViewController = rootVC;
    return window;
}

static void PlayIntroVideo(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gIsPlayingIntro) {
            return;
        }

        // تأكد من وضع ملف الفيديو داخل مجلد التطبيق (.app) باسم intro.mp4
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
        [gIntroWindow makeKeyAndVisible];

        AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:videoURL];
        gIntroPlayer = [AVPlayer playerWithPlayerItem:playerItem];
        gIntroPlayer.actionAtItemEnd = AVPlayerActionAtItemEndNone;

        gIntroPlayerLayer = [AVPlayerLayer playerLayerWithPlayer:gIntroPlayer];
        gIntroPlayerLayer.frame = gIntroWindow.rootViewController.view.bounds;
        gIntroPlayerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        [gIntroWindow.rootViewController.view.layer addSublayer:gIntroPlayerLayer];

        gEndObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                        object:playerItem
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            FadeOutAndCleanupIntro();
        }];

        gFailObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:AVPlayerItemFailedToPlayToEndTimeNotification
                        object:playerItem
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            FadeOutAndCleanupIntro();
        }];

        [gIntroPlayer play];
    });
}

__attribute__((constructor))
static void InitIntroVideoDylib(void) {
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

    // عند فتح التطبيق لأول مرة
    [center addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        // تأخير بسيط جداً لضمان جاهزية الـ WindowScene في iOS 13+
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            PlayIntroVideo();
        });
    }];

    // في كل مرة يرجع المستخدم إلى التطبيق من الخلفية
    [center addObserverForName:UIApplicationWillEnterForegroundNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
        PlayIntroVideo();
    }];
}
