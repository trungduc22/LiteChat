#import "LCAppDelegate.h"
#import "LCChatViewController.h"

@implementation LCAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    (void)application;
    (void)launchOptions;

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    LCChatViewController *chat = [LCChatViewController new];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:chat];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
