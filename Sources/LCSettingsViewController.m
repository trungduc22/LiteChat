#import "LCSettingsViewController.h"
#import "LCTheme.h"
#import "LCModels.h"
#import "LCApiClient.h"

@implementation LCSettingsViewController {
    BOOL _fetchingModels;
    BOOL _testingConn;
    NSString *_statusText;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Cài đặt API & Model";
    [self applyTheme];
}

- (void)applyTheme {
    BOOL dark = [LCTheme isDarkEffective];
    self.tableView.backgroundColor = [LCTheme backgroundGrouped];
    self.tableView.separatorColor = [LCTheme borderColor];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.barStyle = dark ? UIBarStyleBlack : UIBarStyleDefault;
    bar.barTintColor = [LCTheme backgroundElevated];
    bar.tintColor = [LCTheme accentBlue];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    switch (section) {
        case 0: return @"Nhà cung cấp & API Key";
        case 1: return @"Model & Thinking Level (Gemini 4)";
        case 2: return @"System Prompt & Giao diện";
        default: return @"Kiểm tra kết nối";
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if (section == 0) {
        return @"Google AI Studio Free dùng key miễn phí tại aistudio.google.com/apikey. Không gửi key đi đâu ngoài server bạn chọn.";
    }
    if (section == 1) {
        return @"Gemini 4 Hydrogen dùng thinkingLevel (LOW / MEDIUM / HIGH / XHIGH), hỗ trợ 1M context và streaming SSE miễn phí trên AI Studio.";
    }
    if (section == 3 && _statusText.length > 0) {
        return _statusText;
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    switch (section) {
        case 0: return 3; // Provider, API Key, Base URL
        case 1: return 5; // Active Model, Preset/Cached Picker, Fetch Live Models, Thinking Level, Show Thinking
        case 2: return 2; // System Prompt, Theme
        default: return 1; // Test connection
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"set"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"set"];

    cell.backgroundColor = [LCTheme backgroundElevated];
    cell.textLabel.textColor = [LCTheme textPrimary];
    cell.detailTextLabel.textColor = [LCTheme textSecondary];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

    LCSettingsStore *st = [LCSettingsStore shared];
    LCProviderSpec *spec = [LCSettingsStore providerForId:st.providerId];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Nhà cung cấp";
            cell.detailTextLabel.text = spec.displayName;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"API Key";
            NSString *k = [st apiKeyForProvider:spec.providerId];
            if (k.length == 0) {
                cell.detailTextLabel.text = @"Chưa nhập";
                cell.detailTextLabel.textColor = [LCTheme accentAmber];
            } else if (k.length <= 8) {
                cell.detailTextLabel.text = @"••••••••";
            } else {
                cell.detailTextLabel.text = [NSString stringWithFormat:@"••••%@", [k substringFromIndex:k.length - 4]];
            }
        } else {
            cell.textLabel.text = @"Base URL";
            cell.detailTextLabel.text = [st effectiveBaseURLForProvider:spec.providerId];
        }
        return cell;
    }

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Model đang chọn (nhập tay)";
            cell.detailTextLabel.text = st.modelId;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"Chọn từ Preset / Danh sách tải về";
            NSUInteger count = spec.presetModels.count + [st cachedModelsForProvider:spec.providerId].count;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu model", (unsigned long)count];
        } else if (indexPath.row == 2) {
            cell.textLabel.text = _fetchingModels ? @"Đang tải model từ API…" : @"Tải danh sách model mới nhất";
            cell.textLabel.textColor = [LCTheme accentBlue];
            cell.detailTextLabel.text = nil;
            cell.accessoryType = UITableViewCellAccessoryNone;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"Thinking Level (Gemini 4/3)";
            cell.detailTextLabel.text = st.thinkingLevel;
        } else {
            cell.textLabel.text = @"Hiện suy luận (Thinking)";
            cell.detailTextLabel.text = nil;
            cell.accessoryType = UITableViewCellAccessoryNone;
            UISwitch *sw = [UISwitch new];
            sw.on = st.showThinking;
            [sw addTarget:self action:@selector(showThinkingChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
        }
        return cell;
    }

    if (indexPath.section == 2) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"System Prompt";
            cell.detailTextLabel.text = st.systemPrompt.length ? st.systemPrompt : @"(Trống)";
        } else {
            cell.textLabel.text = @"Giao diện";
            LCThemeMode mode = [LCTheme currentMode];
            cell.detailTextLabel.text = (mode == LCThemeModeDark) ? @"Tối" : ((mode == LCThemeModeLight) ? @"Sáng" : @"Theo hệ thống");
        }
        return cell;
    }

    cell.textLabel.text = _testingConn ? @"Đang kiểm tra kết nối…" : @"Kiểm tra kết nối & API Key";
    cell.textLabel.textColor = [LCTheme accentGreen];
    cell.detailTextLabel.text = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    LCSettingsStore *st = [LCSettingsStore shared];
    LCProviderSpec *spec = [LCSettingsStore providerForId:st.providerId];

    if (indexPath.section == 0) {
        if (indexPath.row == 0) [self pickProviderFromView:cell];
        else if (indexPath.row == 1) [self promptApiKeyForProvider:spec];
        else [self promptBaseURLForProvider:spec];
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) [self promptManualModel];
        else if (indexPath.row == 1) [self pickModelFromList:cell];
        else if (indexPath.row == 2) [self fetchLiveModels];
        else if (indexPath.row == 3) [self pickThinkingLevelFromView:cell];
    } else if (indexPath.section == 2) {
        if (indexPath.row == 0) [self promptSystemPrompt];
        else [self pickThemeFromView:cell];
    } else {
        [self testConnection];
    }
}

- (void)showThinkingChanged:(UISwitch *)sw {
    [LCSettingsStore shared].showThinking = sw.isOn;
}

- (void)pickProviderFromView:(UIView *)anchor {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn nhà cung cấp API" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (LCProviderSpec *p in [LCSettingsStore allProviders]) {
        NSString *mark = [p.providerId isEqualToString:st.providerId] ? @"✓ " : @"";
        [sheet addAction:[UIAlertAction actionWithTitle:[mark stringByAppendingString:p.displayName] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            st.providerId = p.providerId;
            [weakSelf.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController && anchor) {
        sheet.popoverPresentationController.sourceView = anchor;
        sheet.popoverPresentationController.sourceRect = anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptApiKeyForProvider:(LCProviderSpec *)spec {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"API Key (%@)", spec.displayName]
                                                                   message:@"Dán API Key của bạn vào bên dưới."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = spec.isGeminiNative ? @"AIza..." : @"sk-...";
        tf.secureTextEntry = YES;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.text = [st apiKeyForProvider:spec.providerId];
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Dán từ Clipboard & Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        NSString *clip = [UIPasteboard generalPasteboard].string ?: @"";
        [st setApiKey:clip forProvider:spec.providerId];
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        [st setApiKey:(alert.textFields.firstObject.text ?: @"") forProvider:spec.providerId];
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptBaseURLForProvider:(LCProviderSpec *)spec {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Base URL"
                                                                   message:[NSString stringWithFormat:@"Mặc định: %@", spec.defaultBaseURL]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.keyboardType = UIKeyboardTypeURL;
        tf.text = [st effectiveBaseURLForProvider:spec.providerId];
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Khôi phục mặc định" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        (void)a;
        [st setCustomBaseURL:@"" forProvider:spec.providerId];
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        [st setCustomBaseURL:(alert.textFields.firstObject.text ?: @"") forProvider:spec.providerId];
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptManualModel {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Nhập Model ID"
                                                                   message:@"Ví dụ: gemini-4-hydrogen, gemma-4-31b-it, gpt-4o-mini"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.text = st.modelId;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        NSString *v = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (v.length > 0) st.modelId = v;
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pickModelFromList:(UIView *)anchor {
    LCSettingsStore *st = [LCSettingsStore shared];
    LCProviderSpec *spec = [LCSettingsStore providerForId:st.providerId];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn Model" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSMutableSet<NSString *> *seen = [NSMutableSet new];
    __weak typeof(self) weakSelf = self;

    for (NSDictionary *m in spec.presetModels) {
        NSString *mid = m[@"id"];
        if (!mid.length || [seen containsObject:mid]) continue;
        [seen addObject:mid];
        NSString *mark = [st.modelId isEqualToString:mid] ? @"✓ " : @"";
        [sheet addAction:[UIAlertAction actionWithTitle:[mark stringByAppendingString:(m[@"label"] ?: mid)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            st.modelId = mid;
            [weakSelf.tableView reloadData];
        }]];
    }

    NSArray<NSString *> *cached = [st cachedModelsForProvider:spec.providerId];
    NSUInteger added = 0;
    for (NSString *mid in cached) {
        if ([seen containsObject:mid]) continue;
        [seen addObject:mid];
        NSString *mark = [st.modelId isEqualToString:mid] ? @"✓ " : @"";
        [sheet addAction:[UIAlertAction actionWithTitle:[mark stringByAppendingString:mid] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            st.modelId = mid;
            [weakSelf.tableView reloadData];
        }]];
        if (++added >= 24) break;
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController && anchor) {
        sheet.popoverPresentationController.sourceView = anchor;
        sheet.popoverPresentationController.sourceRect = anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)fetchLiveModels {
    if (_fetchingModels) return;
    _fetchingModels = YES;
    [self.tableView reloadData];

    LCSettingsStore *st = [LCSettingsStore shared];
    __weak typeof(self) weakSelf = self;
    [[LCApiClient shared] fetchModelsForSettings:st completion:^(NSArray<NSString *> * _Nullable models, NSError * _Nullable error) {
        LCSettingsViewController *strong = weakSelf;
        if (!strong) return;
        strong->_fetchingModels = NO;
        if (error) {
            strong->_statusText = error.localizedDescription;
        } else {
            [st setCachedModels:(models ?: @[]) forProvider:st.providerId];
            strong->_statusText = [NSString stringWithFormat:@"Đã tải %lu model từ API.", (unsigned long)models.count];
        }
        [strong.tableView reloadData];
    }];
}

- (void)pickThinkingLevelFromView:(UIView *)anchor {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Thinking Level (Gemini 4 / 3)"
                                                                   message:@"Gemini 4 Hydrogen mặc định HIGH; dùng LOW để phản hồi cực nhanh hoặc XHIGH cho suy luận sâu."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *lvl in @[@"LOW", @"MEDIUM", @"HIGH", @"XHIGH"]) {
        NSString *mark = [st.thinkingLevel isEqualToString:lvl] ? @"✓ " : @"";
        [sheet addAction:[UIAlertAction actionWithTitle:[mark stringByAppendingString:lvl] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            st.thinkingLevel = lvl;
            [weakSelf.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController && anchor) {
        sheet.popoverPresentationController.sourceView = anchor;
        sheet.popoverPresentationController.sourceRect = anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptSystemPrompt {
    LCSettingsStore *st = [LCSettingsStore shared];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"System Prompt" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = st.systemPrompt;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        st.systemPrompt = alert.textFields.firstObject.text ?: @"";
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)pickThemeFromView:(UIView *)anchor {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn giao diện" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSArray<NSDictionary *> *opts = @[
        @{@"t": @"Tối (Midnight Dark)", @"m": @(LCThemeModeDark)},
        @{@"t": @"Sáng (Daylight)",     @"m": @(LCThemeModeLight)},
        @{@"t": @"Theo hệ thống",       @"m": @(LCThemeModeSystem)}
    ];
    for (NSDictionary *o in opts) {
        [sheet addAction:[UIAlertAction actionWithTitle:o[@"t"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            [LCTheme setMode:(LCThemeMode)[o[@"m"] integerValue]];
            [weakSelf applyTheme];
            [weakSelf.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController && anchor) {
        sheet.popoverPresentationController.sourceView = anchor;
        sheet.popoverPresentationController.sourceRect = anchor.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)testConnection {
    if (_testingConn) return;
    _testingConn = YES;
    _statusText = nil;
    [self.tableView reloadData];

    __weak typeof(self) weakSelf = self;
    [[LCApiClient shared] testConnectionWithSettings:[LCSettingsStore shared] completion:^(BOOL ok, NSString *detail) {
        (void)ok;
        LCSettingsViewController *strong = weakSelf;
        if (!strong) return;
        strong->_testingConn = NO;
        strong->_statusText = detail;
        [strong.tableView reloadData];
    }];
}

@end
