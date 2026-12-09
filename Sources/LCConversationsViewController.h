#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LCConversationsViewController : UITableViewController
@property(nonatomic, copy, nullable) void (^onSelected)(void);
@end

NS_ASSUME_NONNULL_END
