#import "LCChatViewController.h"
#import "LCTheme.h"
#import "LCModels.h"
#import "LCApiClient.h"
#import "LCConversationsViewController.h"
#import "LCSettingsViewController.h"

static NSString *LCSafePrefix(NSString *str, NSUInteger maxLen) {
    if (!str || str.length <= maxLen) return str ?: @"";
    NSRange seq = [str rangeOfComposedCharacterSequenceAtIndex:maxLen];
    NSUInteger end = seq.location != NSNotFound ? seq.location : maxLen;
    return [str substringToIndex:end];
}

#pragma mark - Lightweight Markdown Formatter

static NSAttributedString *LCFormatMessageText(NSString *rawText, UIColor *textColor, BOOL isUserBubble) {
    NSString *input = rawText ?: @"";
    if (input.length == 0) return [[NSAttributedString alloc] initWithString:@""];

    UIFont *bodyFont = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
    UIFont *boldFont = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    UIFont *monoFont = [LCTheme monoFontOfSize:13.0];
    UIColor *codeBg = isUserBubble ? [UIColor colorWithWhite:0.0 alpha:0.22] : [LCTheme codeBackgroundColor];

    NSMutableAttributedString *out = [NSMutableAttributedString new];
    NSDictionary *baseAttrs = @{NSFontAttributeName: bodyFont, NSForegroundColorAttributeName: textColor};

    // Split by fenced code blocks ```
    NSArray<NSString *> *blocks = [input componentsSeparatedByString:@"```"];
    for (NSUInteger bi = 0; bi < blocks.count; bi++) {
        NSString *seg = blocks[bi];
        if (bi % 2 == 1) {
            // Strip optional language tag on first line
            NSString *code = seg;
            NSRange nl = [seg rangeOfString:@"\n"];
            if (nl.location != NSNotFound && nl.location < 24) {
                NSString *firstLine = [[seg substringToIndex:nl.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (![firstLine containsString:@" "]) {
                    code = [seg substringFromIndex:nl.location + 1];
                }
            }
            code = [code stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
            if (code.length > 0) {
                if (out.length > 0 && ![out.string hasSuffix:@"\n"]) {
                    [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:baseAttrs]];
                }
                NSDictionary *codeAttrs = @{
                    NSFontAttributeName: monoFont,
                    NSForegroundColorAttributeName: textColor,
                    NSBackgroundColorAttributeName: codeBg
                };
                [out appendAttributedString:[[NSAttributedString alloc] initWithString:code attributes:codeAttrs]];
                if (bi + 1 < blocks.count) {
                    [out appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:baseAttrs]];
                }
            }
            continue;
        }

        // Inline formatting: **bold** and `code`
        NSMutableAttributedString *partAttr = [[NSMutableAttributedString alloc] initWithString:seg attributes:baseAttrs];

        // Highlight `inline code`
        NSRegularExpression *codeRe = [NSRegularExpression regularExpressionWithPattern:@"`([^`\n]+)`" options:0 error:nil];
        if (codeRe) {
            NSArray<NSTextCheckingResult *> *matches = [codeRe matchesInString:partAttr.string options:0 range:NSMakeRange(0, partAttr.length)];
            for (NSTextCheckingResult *m in [matches reverseObjectEnumerator]) {
                NSString *inner = [partAttr.string substringWithRange:[m rangeAtIndex:1]];
                NSAttributedString *rep = [[NSAttributedString alloc] initWithString:inner attributes:@{
                    NSFontAttributeName: monoFont,
                    NSForegroundColorAttributeName: textColor,
                    NSBackgroundColorAttributeName: codeBg
                }];
                [partAttr replaceCharactersInRange:m.range withAttributedString:rep];
            }
        }

        // Highlight **bold**
        NSRegularExpression *boldRe = [NSRegularExpression regularExpressionWithPattern:@"\\*\\*([^*\n]+)\\*\\*" options:0 error:nil];
        if (boldRe) {
            NSArray<NSTextCheckingResult *> *matches = [boldRe matchesInString:partAttr.string options:0 range:NSMakeRange(0, partAttr.length)];
            for (NSTextCheckingResult *m in [matches reverseObjectEnumerator]) {
                NSString *inner = [partAttr.string substringWithRange:[m rangeAtIndex:1]];
                [partAttr replaceCharactersInRange:m.range
                                        withAttributedString:[[NSAttributedString alloc] initWithString:inner attributes:@{
                                            NSFontAttributeName: boldFont,
                                            NSForegroundColorAttributeName: textColor
                                        }]];
            }
        }

        [out appendAttributedString:partAttr];
    }

    return out;
}

static NSArray<NSString *> *LCExtractCodeBlocks(NSString *rawText) {
    NSArray<NSString *> *parts = [rawText ?: @"" componentsSeparatedByString:@"```"];
    NSMutableArray<NSString *> *codes = [NSMutableArray new];
    for (NSUInteger i = 1; i < parts.count; i += 2) {
        NSString *seg = parts[i];
        NSRange nl = [seg rangeOfString:@"\n"];
        if (nl.location != NSNotFound && nl.location < 24) {
            NSString *first = [[seg substringToIndex:nl.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (![first containsString:@" "]) seg = [seg substringFromIndex:nl.location + 1];
        }
        seg = [seg stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (seg.length > 0) [codes addObject:seg];
    }
    return codes;
}

#pragma mark - Message Cell

@interface LCMessageCell : UITableViewCell
- (void)configureWithMessage:(LCMessage *)msg showThought:(BOOL)showThought streaming:(BOOL)streaming;
@end

@implementation LCMessageCell {
    UIView *_bubbleView;
    UILabel *_roleLabel;
    UIView *_thoughtCard;
    UILabel *_thoughtLabel;
    UILabel *_bodyLabel;
    NSLayoutConstraint *_leadingAlign;
    NSLayoutConstraint *_trailingAlign;
    NSLayoutConstraint *_maxLeftGap;
    NSLayoutConstraint *_maxRightGap;
    NSLayoutConstraint *_thoughtHeightZero;
    NSLayoutConstraint *_thoughtTopSpacing;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _bubbleView = [UIView new];
        _bubbleView.layer.cornerRadius = 15.0;
        _bubbleView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_bubbleView];

        _roleLabel = [UILabel new];
        _roleLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
        _roleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_bubbleView addSubview:_roleLabel];

        _thoughtCard = [UIView new];
        _thoughtCard.layer.cornerRadius = 10.0;
        _thoughtCard.clipsToBounds = YES;
        _thoughtCard.translatesAutoresizingMaskIntoConstraints = NO;
        [_bubbleView addSubview:_thoughtCard];

        _thoughtLabel = [UILabel new];
        _thoughtLabel.font = [UIFont italicSystemFontOfSize:12.5];
        _thoughtLabel.numberOfLines = 0;
        _thoughtLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_thoughtCard addSubview:_thoughtLabel];

        _bodyLabel = [UILabel new];
        _bodyLabel.numberOfLines = 0;
        _bodyLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_bubbleView addSubview:_bodyLabel];

        _leadingAlign = [_bubbleView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12];
        _trailingAlign = [_bubbleView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12];
        _maxLeftGap = [_bubbleView.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.leadingAnchor constant:44];
        _maxRightGap = [_bubbleView.trailingAnchor constraintLessThanOrEqualToAnchor:self.contentView.trailingAnchor constant:-28];

        _thoughtHeightZero = [_thoughtCard.heightAnchor constraintEqualToConstant:0];
        _thoughtTopSpacing = [_thoughtCard.topAnchor constraintEqualToAnchor:_roleLabel.bottomAnchor constant:6];

        NSLayoutConstraint *thoughtBottom = [_thoughtLabel.bottomAnchor constraintEqualToAnchor:_thoughtCard.bottomAnchor constant:-7];
        thoughtBottom.priority = UILayoutPriorityDefaultHigh;

        [NSLayoutConstraint activateConstraints:@[
            [_bubbleView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:5],
            [_bubbleView.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-5],
            [_bubbleView.widthAnchor constraintGreaterThanOrEqualToConstant:88],

            [_roleLabel.topAnchor constraintEqualToAnchor:_bubbleView.topAnchor constant:9],
            [_roleLabel.leadingAnchor constraintEqualToAnchor:_bubbleView.leadingAnchor constant:12],
            [_roleLabel.trailingAnchor constraintEqualToAnchor:_bubbleView.trailingAnchor constant:-12],

            _thoughtTopSpacing,
            [_thoughtCard.leadingAnchor constraintEqualToAnchor:_bubbleView.leadingAnchor constant:10],
            [_thoughtCard.trailingAnchor constraintEqualToAnchor:_bubbleView.trailingAnchor constant:-10],

            [_thoughtLabel.topAnchor constraintEqualToAnchor:_thoughtCard.topAnchor constant:7],
            thoughtBottom,
            [_thoughtLabel.leadingAnchor constraintEqualToAnchor:_thoughtCard.leadingAnchor constant:9],
            [_thoughtLabel.trailingAnchor constraintEqualToAnchor:_thoughtCard.trailingAnchor constant:-9],

            [_bodyLabel.topAnchor constraintEqualToAnchor:_thoughtCard.bottomAnchor constant:6],
            [_bodyLabel.bottomAnchor constraintEqualToAnchor:_bubbleView.bottomAnchor constant:-10],
            [_bodyLabel.leadingAnchor constraintEqualToAnchor:_bubbleView.leadingAnchor constant:12],
            [_bodyLabel.trailingAnchor constraintEqualToAnchor:_bubbleView.trailingAnchor constant:-12],
        ]];
    }
    return self;
}

- (void)configureWithMessage:(LCMessage *)msg showThought:(BOOL)showThought streaming:(BOOL)streaming {
    BOOL isUser = [msg.role isEqualToString:@"user"];
    _leadingAlign.active = !isUser;
    _maxRightGap.active = !isUser;
    _trailingAlign.active = isUser;
    _maxLeftGap.active = isUser;

    if (msg.isError) {
        _bubbleView.backgroundColor = [[LCTheme accentRed] colorWithAlphaComponent:0.16];
        _bubbleView.layer.borderWidth = 1.0;
        _bubbleView.layer.borderColor = [[LCTheme accentRed] colorWithAlphaComponent:0.45].CGColor;
        _roleLabel.text = @"LỖI API";
        _roleLabel.textColor = [LCTheme accentRed];
    } else if (isUser) {
        _bubbleView.backgroundColor = [LCTheme userBubbleColor];
        _bubbleView.layer.borderWidth = 0.0;
        _roleLabel.text = msg.imageBase64.length > 0 ? @"BẠN · ẢNH" : @"BẠN";
        _roleLabel.textColor = [[LCTheme textOnUserBubble] colorWithAlphaComponent:0.78];
    } else {
        _bubbleView.backgroundColor = [LCTheme assistantBubbleColor];
        _bubbleView.layer.borderWidth = 0.5;
        _bubbleView.layer.borderColor = [LCTheme borderColor].CGColor;
        _roleLabel.text = streaming ? @"LITECHAT · ĐANG TRẢ LỜI…" : @"LITECHAT";
        _roleLabel.textColor = streaming ? [LCTheme accentGreen] : [LCTheme textSecondary];
    }

    BOOL hasThought = !isUser && showThought && msg.thoughtText.length > 0;
    _thoughtCard.hidden = !hasThought;
    _thoughtHeightZero.active = !hasThought;
    _thoughtTopSpacing.constant = hasThought ? 6.0 : 0.0;
    if (hasThought) {
        _thoughtCard.backgroundColor = [LCTheme thoughtBubbleColor];
        NSString *t = msg.thoughtText;
        if (!msg.thoughtExpanded && t.length > 260) {
            t = [LCSafePrefix(t, 260) stringByAppendingString:@"… (chạm để xem hết suy luận)"];
        }
        _thoughtLabel.text = [NSString stringWithFormat:@"Suy luận:\n%@", t];
        _thoughtLabel.textColor = [LCTheme accentPurple];
    } else {
        _thoughtLabel.text = @"";
    }

    UIColor *bodyColor = isUser ? [LCTheme textOnUserBubble] : (msg.isError ? [LCTheme accentRed] : [LCTheme textPrimary]);
    NSString *display = msg.text;
    if (!isUser && display.length == 0 && streaming) {
        display = (msg.thoughtText.length > 0) ? @"Đang tổng hợp câu trả lời…" : @"Đang suy nghĩ…";
    }
    _bodyLabel.attributedText = LCFormatMessageText(display, bodyColor, isUser);
}

@end

#pragma mark - Chat View Controller

@interface LCChatViewController () <UITableViewDataSource, UITableViewDelegate, UITextViewDelegate, UINavigationControllerDelegate, UIImagePickerControllerDelegate>
@end

@implementation LCChatViewController {
    UITableView *_tableView;
    UIView *_composerBar;
    UIView *_imageChip;
    UILabel *_imageChipLabel;
    UIButton *_attachBtn;
    UITextView *_inputView;
    UILabel *_placeholderLabel;
    UIButton *_sendBtn;
    UIButton *_titleBtn;

    NSLayoutConstraint *_composerBottom;
    NSLayoutConstraint *_inputHeight;
    NSLayoutConstraint *_chipHeightZero;

    BOOL _streaming;
    LCMessage *_streamingMessage;
    NSTimer *_flushTimer;
    BOOL _needsTableRefresh;
    NSString *_pendingImageBase64;
}

- (void)dealloc {
    [_flushTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self setupNavBar];
    [self setupViews];
    [self applyThemeColors];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self applyThemeColors];
    [self updateTitlePill];
    [_tableView reloadData];
    [self scrollToBottomAnimated:NO];
}

- (void)setupNavBar {
    UIBarButtonItem *convItem = [[UIBarButtonItem alloc] initWithTitle:@"≡ Chat"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(openConversations)];
    UIBarButtonItem *newItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCompose
                                                                             target:self
                                                                             action:@selector(newChatTapped)];
    self.navigationItem.leftBarButtonItems = @[convItem, newItem];

    UIBarButtonItem *settingsItem = [[UIBarButtonItem alloc] initWithTitle:@"Cài đặt"
                                                                     style:UIBarButtonItemStylePlain
                                                                    target:self
                                                                    action:@selector(openSettings)];
    self.navigationItem.rightBarButtonItem = settingsItem;

    _titleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    _titleBtn.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    _titleBtn.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _titleBtn.contentEdgeInsets = UIEdgeInsetsMake(4, 10, 4, 10);
    _titleBtn.layer.cornerRadius = 12.0;
    [_titleBtn addTarget:self action:@selector(quickSwitchTapped) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _titleBtn;
    [self updateTitlePill];
}

- (void)setupViews {
    _tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _tableView.estimatedRowHeight = 76.0;
    _tableView.rowHeight = UITableViewAutomaticDimension;
    [_tableView registerClass:[LCMessageCell class] forCellReuseIdentifier:@"msg"];
    _tableView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_tableView];

    _composerBar = [UIView new];
    _composerBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_composerBar];

    _imageChip = [UIView new];
    _imageChip.layer.cornerRadius = 8.0;
    _imageChip.clipsToBounds = YES;
    _imageChip.translatesAutoresizingMaskIntoConstraints = NO;
    [_composerBar addSubview:_imageChip];

    _imageChipLabel = [UILabel new];
    _imageChipLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    _imageChipLabel.text = @"Đã đính kèm 1 ảnh (chạm để gỡ)";
    _imageChipLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_imageChip addSubview:_imageChipLabel];

    UIButton *clearImgBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    clearImgBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [clearImgBtn setTitle:@"×" forState:UIControlStateNormal];
    clearImgBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    [clearImgBtn addTarget:self action:@selector(clearPendingImage) forControlEvents:UIControlEventTouchUpInside];
    [_imageChip addSubview:clearImgBtn];

    _attachBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_attachBtn setTitle:@"+" forState:UIControlStateNormal];
    _attachBtn.titleLabel.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightMedium];
    _attachBtn.layer.cornerRadius = 17.0;
    [_attachBtn addTarget:self action:@selector(attachTapped) forControlEvents:UIControlEventTouchUpInside];
    _attachBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_composerBar addSubview:_attachBtn];

    _inputView = [UITextView new];
    _inputView.font = [UIFont systemFontOfSize:15.0];
    _inputView.layer.cornerRadius = 16.0;
    _inputView.layer.borderWidth = 0.8;
    _inputView.textContainerInset = UIEdgeInsetsMake(8, 10, 8, 10);
    _inputView.scrollEnabled = NO;
    _inputView.delegate = self;
    _inputView.translatesAutoresizingMaskIntoConstraints = NO;
    [_composerBar addSubview:_inputView];

    _placeholderLabel = [UILabel new];
    _placeholderLabel.text = @"Nhắn gì đó…";
    _placeholderLabel.font = [UIFont systemFontOfSize:15.0];
    _placeholderLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [_inputView addSubview:_placeholderLabel];

    _sendBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_sendBtn setTitle:@"Gửi" forState:UIControlStateNormal];
    _sendBtn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
    _sendBtn.layer.cornerRadius = 17.0;
    [_sendBtn addTarget:self action:@selector(sendOrStopTapped) forControlEvents:UIControlEventTouchUpInside];
    _sendBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [_composerBar addSubview:_sendBtn];

    _composerBottom = [_composerBar.bottomAnchor constraintEqualToAnchor:[LCTheme safeBottomAnchorForViewController:self]];
    _inputHeight = [_inputView.heightAnchor constraintEqualToConstant:36.0];
    _chipHeightZero = [_imageChip.heightAnchor constraintEqualToConstant:0.0];

    [NSLayoutConstraint activateConstraints:@[
        [_tableView.topAnchor constraintEqualToAnchor:[LCTheme safeTopAnchorForViewController:self]],
        [_tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_tableView.bottomAnchor constraintEqualToAnchor:_composerBar.topAnchor],

        [_composerBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_composerBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        _composerBottom,

        [_imageChip.topAnchor constraintEqualToAnchor:_composerBar.topAnchor constant:6],
        [_imageChip.leadingAnchor constraintEqualToAnchor:_composerBar.leadingAnchor constant:12],
        [_imageChip.trailingAnchor constraintEqualToAnchor:_composerBar.trailingAnchor constant:-12],
        _chipHeightZero,

        [_imageChipLabel.leadingAnchor constraintEqualToAnchor:_imageChip.leadingAnchor constant:10],
        [_imageChipLabel.centerYAnchor constraintEqualToAnchor:_imageChip.centerYAnchor],
        [clearImgBtn.trailingAnchor constraintEqualToAnchor:_imageChip.trailingAnchor constant:-6],
        [clearImgBtn.centerYAnchor constraintEqualToAnchor:_imageChip.centerYAnchor],
        [clearImgBtn.widthAnchor constraintEqualToConstant:28],

        [_attachBtn.leadingAnchor constraintEqualToAnchor:_composerBar.leadingAnchor constant:8],
        [_attachBtn.bottomAnchor constraintEqualToAnchor:_composerBar.bottomAnchor constant:-8],
        [_attachBtn.widthAnchor constraintEqualToConstant:34],
        [_attachBtn.heightAnchor constraintEqualToConstant:34],

        [_inputView.topAnchor constraintEqualToAnchor:_imageChip.bottomAnchor constant:6],
        [_inputView.bottomAnchor constraintEqualToAnchor:_composerBar.bottomAnchor constant:-8],
        [_inputView.leadingAnchor constraintEqualToAnchor:_attachBtn.trailingAnchor constant:6],
        [_inputView.trailingAnchor constraintEqualToAnchor:_sendBtn.leadingAnchor constant:-6],
        _inputHeight,

        [_placeholderLabel.leadingAnchor constraintEqualToAnchor:_inputView.leadingAnchor constant:14],
        [_placeholderLabel.topAnchor constraintEqualToAnchor:_inputView.topAnchor constant:8],

        [_sendBtn.trailingAnchor constraintEqualToAnchor:_composerBar.trailingAnchor constant:-8],
        [_sendBtn.bottomAnchor constraintEqualToAnchor:_composerBar.bottomAnchor constant:-8],
        [_sendBtn.widthAnchor constraintEqualToConstant:58],
        [_sendBtn.heightAnchor constraintEqualToConstant:34],
    ]];
}

- (void)applyThemeColors {
    BOOL dark = [LCTheme isDarkEffective];
    self.view.backgroundColor = [LCTheme backgroundPrimary];
    _tableView.backgroundColor = [LCTheme backgroundPrimary];
    _composerBar.backgroundColor = [LCTheme backgroundElevated];
    _imageChip.backgroundColor = [[LCTheme accentBlue] colorWithAlphaComponent:0.18];
    _imageChipLabel.textColor = [LCTheme accentBlue];

    _inputView.backgroundColor = [LCTheme backgroundPrimary];
    _inputView.textColor = [LCTheme textPrimary];
    _inputView.layer.borderColor = [LCTheme borderColor].CGColor;
    _inputView.keyboardAppearance = dark ? UIKeyboardAppearanceDark : UIKeyboardAppearanceLight;
    _placeholderLabel.textColor = [LCTheme textSecondary];

    _attachBtn.backgroundColor = [LCTheme backgroundPrimary];
    [_attachBtn setTitleColor:[LCTheme accentBlue] forState:UIControlStateNormal];

    [_sendBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _sendBtn.backgroundColor = _streaming ? [LCTheme accentRed] : [LCTheme accentBlue];

    _titleBtn.backgroundColor = [[LCTheme accentBlue] colorWithAlphaComponent:0.14];
    [_titleBtn setTitleColor:[LCTheme accentBlue] forState:UIControlStateNormal];

    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.barStyle = dark ? UIBarStyleBlack : UIBarStyleDefault;
    bar.barTintColor = [LCTheme backgroundElevated];
    bar.tintColor = [LCTheme accentBlue];
    bar.translucent = NO;
}

- (void)updateTitlePill {
    LCSettingsStore *st = [LCSettingsStore shared];
    NSString *shortModel = st.modelId;
    if ([shortModel hasPrefix:@"gemini-4-"]) {
        shortModel = [shortModel stringByReplacingOccurrencesOfString:@"gemini-4-" withString:@"G4 "];
    } else if ([shortModel hasPrefix:@"gemini-"]) {
        shortModel = [shortModel stringByReplacingOccurrencesOfString:@"gemini-" withString:@"G"];
    }
    NSString *title = st.providerId.length && [[LCSettingsStore providerForId:st.providerId] isGeminiNative] && [[st.modelId lowercaseString] hasPrefix:@"gemini-"]
        ? [NSString stringWithFormat:@"%@ · %@ ▾", shortModel, st.thinkingLevel]
        : [NSString stringWithFormat:@"%@ ▾", shortModel];
    [_titleBtn setTitle:title forState:UIControlStateNormal];
    [_titleBtn sizeToFit];
}

#pragma mark - Navigation & Quick Switcher

- (void)quickSwitchTapped {
    LCSettingsStore *st = [LCSettingsStore shared];
    LCProviderSpec *spec = [LCSettingsStore providerForId:st.providerId];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:spec.displayName
                                                                   message:[NSString stringWithFormat:@"Đang chọn: %@", st.modelId]
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;

    for (NSDictionary *m in spec.presetModels) {
        NSString *mid = m[@"id"];
        NSString *label = m[@"label"] ?: mid;
        NSString *mark = [st.modelId isEqualToString:mid] ? @"✓ " : @"";
        [sheet addAction:[UIAlertAction actionWithTitle:[mark stringByAppendingString:label]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            (void)a;
            st.modelId = mid;
            [LCConversationStore shared].activeConversation.modelId = mid;
            [weakSelf updateTitlePill];
        }]];
    }

    if (spec.isGeminiNative && [[st.modelId lowercaseString] hasPrefix:@"gemini-"]) {
        NSArray<NSString *> *levels = @[@"LOW", @"MEDIUM", @"HIGH", @"XHIGH"];
        for (NSString *lvl in levels) {
            NSString *mark = [st.thinkingLevel isEqualToString:lvl] ? @"✓ " : @"";
            [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@Thinking: %@", mark, lvl]
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(UIAlertAction *a) {
                (void)a;
                st.thinkingLevel = lvl;
                [weakSelf updateTitlePill];
            }]];
        }
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Mở Cài đặt đầy đủ…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        [weakSelf openSettings];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];

    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = _titleBtn;
        sheet.popoverPresentationController.sourceRect = _titleBtn.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)openConversations {
    LCConversationsViewController *vc = [[LCConversationsViewController alloc] initWithStyle:[LCTheme preferredGroupedTableStyle]];
    __weak typeof(self) weakSelf = self;
    vc.onSelected = ^{
        LCChatViewController *strong = weakSelf;
        if (!strong) return;
        [strong->_tableView reloadData];
        [strong scrollToBottomAnimated:NO];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openSettings {
    LCSettingsViewController *vc = [[LCSettingsViewController alloc] initWithStyle:[LCTheme preferredGroupedTableStyle]];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)newChatTapped {
    if (_streaming) return;
    [[LCConversationStore shared] createNewConversation];
    [_tableView reloadData];
}

#pragma mark - Image Attachment

- (void)attachTapped {
    if (_streaming) return;
    UIImagePickerController *picker = [UIImagePickerController new];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)clearPendingImage {
    _pendingImageBase64 = nil;
    _chipHeightZero.active = YES;
    _chipHeightZero.constant = 0.0;
    [UIView animateWithDuration:0.15 animations:^{
        [self.view layoutIfNeeded];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *,id> *)info {
    [picker dismissViewControllerAnimated:YES completion:nil];
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    if (!img) return;

    CGFloat maxDim = 1024.0;
    CGSize sz = img.size;
    CGFloat scale = MIN(1.0, maxDim / MAX(1.0, MAX(sz.width, sz.height)));
    CGSize target = CGSizeMake(floor(sz.width * scale), floor(sz.height * scale));
    UIGraphicsBeginImageContextWithOptions(target, YES, 1.0);
    [img drawInRect:CGRectMake(0, 0, target.width, target.height)];
    UIImage *resized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    NSData *jpeg = UIImageJPEGRepresentation(resized ?: img, 0.65);
    if (jpeg) {
        _pendingImageBase64 = [jpeg base64EncodedStringWithOptions:0];
        _chipHeightZero.constant = 28.0;
        _chipHeightZero.active = YES;
        [UIView animateWithDuration:0.15 animations:^{
            [self.view layoutIfNeeded];
        }];
    }
}

#pragma mark - Composer & Keyboard

- (void)textViewDidChange:(UITextView *)textView {
    _placeholderLabel.hidden = textView.text.length > 0;
    CGSize fitting = [textView sizeThatFits:CGSizeMake(textView.bounds.size.width, CGFLOAT_MAX)];
    CGFloat clamped = MIN(110.0, MAX(36.0, ceil(fitting.height)));
    _inputView.scrollEnabled = fitting.height > 110.0;
    if (fabs(_inputHeight.constant - clamped) > 0.5) {
        _inputHeight.constant = clamped;
        [self.view layoutIfNeeded];
    }
}

- (void)keyboardChanged:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect local = [self.view convertRect:endFrame fromView:nil];
    CGFloat duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    CGFloat overlap = MAX(0.0, CGRectGetHeight(self.view.bounds) - local.origin.y);

    // Subtract safe-area bottom when keyboard is open
    CGFloat safeBottom = 0.0;
#if defined(__IPHONE_11_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_11_0
    if (@available(iOS 11.0, *)) {
        safeBottom = self.view.safeAreaInsets.bottom;
    }
#endif
    _composerBottom.constant = -MAX(0.0, overlap - safeBottom);
    [UIView animateWithDuration:duration > 0 ? duration : 0.25 animations:^{
        [self.view layoutIfNeeded];
    }];
    [self scrollToBottomAnimated:NO];
}

#pragma mark - Send / Stream

- (void)sendOrStopTapped {
    if (_streaming) {
        [[LCApiClient shared] cancelCurrentRequest];
        return;
    }

    NSString *prompt = [_inputView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (prompt.length == 0 && _pendingImageBase64.length == 0) return;

    LCSettingsStore *st = [LCSettingsStore shared];
    LCConversation *conv = [LCConversationStore shared].activeConversation;
    conv.providerId = st.providerId;
    conv.modelId = st.modelId;
    conv.updatedAt = [[NSDate date] timeIntervalSince1970];
    if (conv.messages.count == 0 && prompt.length > 0) {
        conv.title = prompt.length > 36 ? [LCSafePrefix(prompt, 36) stringByAppendingString:@"…"] : prompt;
    }

    LCMessage *userMsg = [LCMessage messageWithRole:@"user" text:(prompt.length ? prompt : @"Phân tích ảnh này giúp tôi.")];
    userMsg.imageBase64 = _pendingImageBase64;
    [conv.messages addObject:userMsg];

    _inputView.text = @"";
    [self textViewDidChange:_inputView];
    [self clearPendingImage];

    [self startStreamingResponseForConversation:conv];
    [_inputView resignFirstResponder];
}

- (void)startStreamingResponseForConversation:(LCConversation *)conv {
    LCSettingsStore *st = [LCSettingsStore shared];
    LCMessage *assistant = [LCMessage messageWithRole:@"assistant" text:@""];
    [conv.messages addObject:assistant];

    _streaming = YES;
    _streamingMessage = assistant;
    [_sendBtn setTitle:@"Dừng" forState:UIControlStateNormal];
    _sendBtn.backgroundColor = [LCTheme accentRed];
    [_tableView reloadData];
    [self scrollToBottomAnimated:YES];

    [_flushTimer invalidate];
    __weak typeof(self) weakSelf = self;
    _flushTimer = [NSTimer scheduledTimerWithTimeInterval:0.09 repeats:YES block:^(NSTimer *timer) {
        (void)timer;
        [weakSelf flushStreamingUI];
    }];

    [[LCApiClient shared] streamChatForConversation:conv
                                           settings:st
                                     onThoughtDelta:^(NSString *delta) {
        assistant.thoughtText = [assistant.thoughtText stringByAppendingString:delta];
        LCChatViewController *strong = weakSelf;
        if (strong) strong->_needsTableRefresh = YES;
    }
                                        onTextDelta:^(NSString *delta) {
        assistant.text = [assistant.text stringByAppendingString:delta];
        LCChatViewController *strong = weakSelf;
        if (strong) strong->_needsTableRefresh = YES;
    }
                                       onCompletion:^(NSError * _Nullable error) {
        LCChatViewController *strong = weakSelf;
        if (!strong) return;
        [strong->_flushTimer invalidate];
        strong->_flushTimer = nil;
        strong->_streaming = NO;
        strong->_streamingMessage = nil;
        [strong->_sendBtn setTitle:@"Gửi" forState:UIControlStateNormal];
        strong->_sendBtn.backgroundColor = [LCTheme accentBlue];

        if (error) {
            assistant.isError = YES;
            if (assistant.text.length > 0) {
                assistant.text = [assistant.text stringByAppendingFormat:@"\n\n[Lỗi: %@]", error.localizedDescription];
            } else {
                assistant.text = error.localizedDescription;
            }
        } else if (assistant.text.length == 0 && assistant.thoughtText.length == 0) {
            assistant.text = @"(Đã dừng)";
        }

        conv.updatedAt = [[NSDate date] timeIntervalSince1970];
        [[LCConversationStore shared] save];
        [strong->_tableView reloadData];
        [strong scrollToBottomAnimated:YES];
    }];
}

- (void)flushStreamingUI {
    if (!_needsTableRefresh) return;
    _needsTableRefresh = NO;
    [UIView performWithoutAnimation:^{
        [_tableView reloadData];
    }];
    [self scrollToBottomAnimated:NO];
}

- (void)scrollToBottomAnimated:(BOOL)animated {
    NSInteger modelCount = (NSInteger)[LCConversationStore shared].activeConversation.messages.count;
    if (modelCount <= 0 || [_tableView numberOfSections] <= 0) return;
    NSInteger tableRows = [_tableView numberOfRowsInSection:0];
    NSInteger targetRow = MIN(modelCount, tableRows) - 1;
    if (targetRow < 0) return;
    NSIndexPath *last = [NSIndexPath indexPathForRow:targetRow inSection:0];
    [_tableView scrollToRowAtIndexPath:last atScrollPosition:UITableViewScrollPositionBottom animated:animated];
}

#pragma mark - TableView

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return (NSInteger)[LCConversationStore shared].activeConversation.messages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    LCMessageCell *cell = [tableView dequeueReusableCellWithIdentifier:@"msg" forIndexPath:indexPath];
    LCMessage *m = [LCConversationStore shared].activeConversation.messages[(NSUInteger)indexPath.row];
    [cell configureWithMessage:m
                   showThought:[LCSettingsStore shared].showThinking
                     streaming:(_streaming && m == _streamingMessage)];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    LCConversation *conv = [LCConversationStore shared].activeConversation;
    if (indexPath.row >= (NSInteger)conv.messages.count) return;
    LCMessage *m = conv.messages[(NSUInteger)indexPath.row];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Sao chép nội dung" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        [UIPasteboard generalPasteboard].string = m.text ?: @"";
    }]];

    NSArray<NSString *> *codes = LCExtractCodeBlocks(m.text);
    if (codes.count > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Sao chép khối code" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            [UIPasteboard generalPasteboard].string = [codes componentsJoinedByString:@"\n\n"];
        }]];
    }

    if (m.thoughtText.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:(m.thoughtExpanded ? @"Thu gọn phần suy luận" : @"Xem hết phần suy luận")
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            (void)a;
            m.thoughtExpanded = !m.thoughtExpanded;
            [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        }]];
    }

    if (!_streaming && indexPath.row == (NSInteger)conv.messages.count - 1 && [m.role isEqualToString:@"assistant"]) {
        __weak typeof(self) weakSelf = self;
        [sheet addAction:[UIAlertAction actionWithTitle:@"Thử gửi lại lượt cuối" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            [conv.messages removeLastObject];
            [weakSelf startStreamingResponseForConversation:conv];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController && cell) {
        sheet.popoverPresentationController.sourceView = cell;
        sheet.popoverPresentationController.sourceRect = cell.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

@end
