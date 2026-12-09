#import "LCConversationsViewController.h"
#import "LCTheme.h"
#import "LCModels.h"

@implementation LCConversationsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Lịch sử trò chuyện";
    self.tableView.backgroundColor = [LCTheme backgroundGrouped];
    self.tableView.separatorColor = [LCTheme borderColor];

    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.barStyle = [LCTheme isDarkEffective] ? UIBarStyleBlack : UIBarStyleDefault;
    bar.barTintColor = [LCTheme backgroundElevated];
    bar.tintColor = [LCTheme accentBlue];
    bar.translucent = NO;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                           target:self
                                                                                           action:@selector(closeTapped)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                            target:self
                                                                                            action:@selector(newTapped)];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)newTapped {
    [[LCConversationStore shared] createNewConversation];
    if (self.onSelected) self.onSelected();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return (NSInteger)[LCConversationStore shared].conversations.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"conv"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"conv"];

    LCConversation *c = [LCConversationStore shared].conversations[(NSUInteger)indexPath.row];
    BOOL isActive = (c == [LCConversationStore shared].activeConversation);

    cell.backgroundColor = [LCTheme backgroundElevated];
    cell.textLabel.text = c.title ?: @"Đoạn chat";
    cell.textLabel.textColor = isActive ? [LCTheme accentBlue] : [LCTheme textPrimary];
    cell.textLabel.font = [UIFont systemFontOfSize:15.0 weight:isActive ? UIFontWeightSemibold : UIFontWeightRegular];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %lu tin nhắn", c.modelId ?: @"", (unsigned long)c.messages.count];
    cell.detailTextLabel.textColor = [LCTheme textSecondary];
    cell.accessoryType = isActive ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    LCConversation *c = [LCConversationStore shared].conversations[(NSUInteger)indexPath.row];
    [[LCConversationStore shared] setActiveConversation:c];
    [LCSettingsStore shared].providerId = c.providerId;
    [LCSettingsStore shared].modelId = c.modelId;
    if (self.onSelected) self.onSelected();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [[LCConversationStore shared] deleteConversationAtIndex:(NSUInteger)indexPath.row];
        [tableView reloadData];
        if (self.onSelected) self.onSelected();
    }
}

@end
