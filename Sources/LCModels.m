#import "LCModels.h"

@implementation LCProviderSpec
@end

static NSString *const kKeyProviderId = @"lc.providerId";
static NSString *const kKeyModelMap = @"lc.modelMap";
static NSString *const kKeyApiKeys = @"lc.apiKeyMap";
static NSString *const kKeyCustomUrls = @"lc.customUrlMap";
static NSString *const kKeyCachedModels = @"lc.cachedModelsMap";
static NSString *const kKeyThinkingLevel = @"lc.thinkingLevel";
static NSString *const kKeyShowThinking = @"lc.showThinking";
static NSString *const kKeySystemPrompt = @"lc.systemPrompt";

@implementation LCSettingsStore

+ (instancetype)shared {
    static LCSettingsStore *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [LCSettingsStore new];
    });
    return inst;
}

+ (NSArray<LCProviderSpec *> *)allProviders {
    static NSArray<LCProviderSpec *> *specs = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        LCProviderSpec *gemini = [LCProviderSpec new];
        gemini.providerId = @"gemini";
        gemini.displayName = @"Google AI Studio (Free)";
        gemini.defaultBaseURL = @"https://generativelanguage.googleapis.com/v1beta";
        gemini.defaultModel = @"gemini-4-hydrogen";
        gemini.isGeminiNative = YES;
        gemini.presetModels = @[
            @{@"id": @"gemini-4-hydrogen",   @"label": @"Gemini 4 Hydrogen (Free · 1M · Thinking)"},
            @{@"id": @"gemini-3.8-flash",     @"label": @"Gemini 3.8 Flash (Free · Nhanh)"},
            @{@"id": @"gemini-3.6-flash",     @"label": @"Gemini 3.6 Flash (Free)"},
            @{@"id": @"gemini-3.5-flash-lite",@"label": @"Gemini 3.5 Flash-Lite (Free · Siêu nhẹ)"},
            @{@"id": @"gemma-4-31b-it",       @"label": @"Gemma 4 31B (Open · Free)"},
            @{@"id": @"gemma-4-26b-a4b-it",   @"label": @"Gemma 4 26B A4B (Open · Free)"}
        ];

        LCProviderSpec *openrouter = [LCProviderSpec new];
        openrouter.providerId = @"openrouter";
        openrouter.displayName = @"OpenRouter";
        openrouter.defaultBaseURL = @"https://openrouter.ai/api/v1";
        openrouter.defaultModel = @"google/gemma-4-31b-it:free";
        openrouter.presetModels = @[
            @{@"id": @"google/gemma-4-31b-it:free", @"label": @"Gemma 4 31B Free"},
            @{@"id": @"deepseek/deepseek-r1:free",  @"label": @"DeepSeek R1 Free"},
            @{@"id": @"meta-llama/llama-3.3-70b-instruct:free", @"label": @"Llama 3.3 70B Free"}
        ];

        LCProviderSpec *groq = [LCProviderSpec new];
        groq.providerId = @"groq";
        groq.displayName = @"Groq (Free RPM cao)";
        groq.defaultBaseURL = @"https://api.groq.com/openai/v1";
        groq.defaultModel = @"llama-3.3-70b-versatile";
        groq.presetModels = @[
            @{@"id": @"llama-3.3-70b-versatile", @"label": @"Llama 3.3 70B Versatile"},
            @{@"id": @"llama-3.1-8b-instant",    @"label": @"Llama 3.1 8B Instant"},
            @{@"id": @"qwen-qwq-32b",            @"label": @"Qwen QwQ 32B"}
        ];

        LCProviderSpec *deepseek = [LCProviderSpec new];
        deepseek.providerId = @"deepseek";
        deepseek.displayName = @"DeepSeek";
        deepseek.defaultBaseURL = @"https://api.deepseek.com/v1";
        deepseek.defaultModel = @"deepseek-chat";
        deepseek.presetModels = @[
            @{@"id": @"deepseek-chat",     @"label": @"DeepSeek V3 Chat"},
            @{@"id": @"deepseek-reasoner", @"label": @"DeepSeek R1 Reasoner"}
        ];

        LCProviderSpec *openai = [LCProviderSpec new];
        openai.providerId = @"openai";
        openai.displayName = @"OpenAI";
        openai.defaultBaseURL = @"https://api.openai.com/v1";
        openai.defaultModel = @"gpt-4o-mini";
        openai.presetModels = @[
            @{@"id": @"gpt-4o-mini", @"label": @"GPT-4o mini"},
            @{@"id": @"gpt-4o",      @"label": @"GPT-4o"}
        ];

        LCProviderSpec *ollama = [LCProviderSpec new];
        ollama.providerId = @"ollama";
        ollama.displayName = @"Ollama / LM Studio (LAN)";
        ollama.defaultBaseURL = @"http://192.168.1.100:11434/v1";
        ollama.defaultModel = @"qwen2.5:7b";
        ollama.presetModels = @[
            @{@"id": @"qwen2.5:7b",  @"label": @"Qwen 2.5 7B"},
            @{@"id": @"gemma3:4b",   @"label": @"Gemma 3 4B"}
        ];

        LCProviderSpec *custom = [LCProviderSpec new];
        custom.providerId = @"custom";
        custom.displayName = @"Custom OpenAI-Compatible";
        custom.defaultBaseURL = @"https://api.openai.com/v1";
        custom.defaultModel = @"gpt-4o-mini";
        custom.presetModels = @[];

        specs = @[gemini, openrouter, groq, deepseek, openai, ollama, custom];
    });
    return specs;
}

+ (LCProviderSpec *)providerForId:(NSString *)providerId {
    for (LCProviderSpec *s in [self allProviders]) {
        if ([s.providerId isEqualToString:providerId]) return s;
    }
    return [self allProviders].firstObject;
}

- (NSString *)providerId {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:kKeyProviderId];
    return v.length ? v : @"gemini";
}

- (void)setProviderId:(NSString *)providerId {
    [[NSUserDefaults standardUserDefaults] setObject:(providerId ?: @"gemini") forKey:kKeyProviderId];
}

- (NSString *)modelId {
    NSString *pid = self.providerId;
    NSDictionary *map = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyModelMap];
    NSString *m = [map[pid] isKindOfClass:NSString.class] ? map[pid] : nil;
    if (m.length) return m;
    return [LCSettingsStore providerForId:pid].defaultModel;
}

- (void)setModelId:(NSString *)modelId {
    NSString *pid = self.providerId;
    NSMutableDictionary *map = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyModelMap] mutableCopy] ?: [NSMutableDictionary new];
    map[pid] = modelId ?: [LCSettingsStore providerForId:pid].defaultModel;
    [[NSUserDefaults standardUserDefaults] setObject:map forKey:kKeyModelMap];
}

- (NSString *)thinkingLevel {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:kKeyThinkingLevel];
    if ([@[@"LOW", @"MEDIUM", @"HIGH", @"XHIGH"] containsObject:v]) return v;
    return @"HIGH";
}

- (void)setThinkingLevel:(NSString *)thinkingLevel {
    NSString *up = [thinkingLevel uppercaseString];
    if (![@[@"LOW", @"MEDIUM", @"HIGH", @"XHIGH"] containsObject:up]) up = @"HIGH";
    [[NSUserDefaults standardUserDefaults] setObject:up forKey:kKeyThinkingLevel];
}

- (BOOL)showThinking {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:kKeyShowThinking] == nil) return YES;
    return [ud boolForKey:kKeyShowThinking];
}

- (void)setShowThinking:(BOOL)showThinking {
    [[NSUserDefaults standardUserDefaults] setBool:showThinking forKey:kKeyShowThinking];
}

- (NSString *)systemPrompt {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:kKeySystemPrompt];
    return v ?: @"Trả lời súc tích, rõ ràng, ưu tiên tiếng Việt khi người dùng hỏi tiếng Việt.";
}

- (void)setSystemPrompt:(NSString *)systemPrompt {
    [[NSUserDefaults standardUserDefaults] setObject:(systemPrompt ?: @"") forKey:kKeySystemPrompt];
}

- (NSString *)apiKeyForProvider:(NSString *)providerId {
    NSDictionary *map = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyApiKeys];
    NSString *v = map[providerId ?: @"gemini"];
    return [v isKindOfClass:NSString.class] ? v : @"";
}

- (void)setApiKey:(NSString *)apiKey forProvider:(NSString *)providerId {
    NSMutableDictionary *map = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyApiKeys] mutableCopy] ?: [NSMutableDictionary new];
    map[providerId ?: @"gemini"] = [apiKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    [[NSUserDefaults standardUserDefaults] setObject:map forKey:kKeyApiKeys];
}

- (NSString *)effectiveBaseURLForProvider:(NSString *)providerId {
    NSDictionary *map = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyCustomUrls];
    NSString *v = map[providerId ?: @"gemini"];
    if ([v isKindOfClass:NSString.class] && v.length) {
        while ([v hasSuffix:@"/"]) v = [v substringToIndex:v.length - 1];
        return v;
    }
    return [LCSettingsStore providerForId:providerId].defaultBaseURL;
}

- (void)setCustomBaseURL:(NSString *)url forProvider:(NSString *)providerId {
    NSMutableDictionary *map = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyCustomUrls] mutableCopy] ?: [NSMutableDictionary new];
    NSString *trimmed = [url stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (trimmed.length) map[providerId ?: @"gemini"] = trimmed;
    else [map removeObjectForKey:providerId ?: @"gemini"];
    [[NSUserDefaults standardUserDefaults] setObject:map forKey:kKeyCustomUrls];
}

- (NSArray<NSString *> *)cachedModelsForProvider:(NSString *)providerId {
    NSDictionary *map = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyCachedModels];
    NSArray *arr = map[providerId ?: @"gemini"];
    return [arr isKindOfClass:NSArray.class] ? arr : @[];
}

- (void)setCachedModels:(NSArray<NSString *> *)models forProvider:(NSString *)providerId {
    NSMutableDictionary *map = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kKeyCachedModels] mutableCopy] ?: [NSMutableDictionary new];
    map[providerId ?: @"gemini"] = models ?: @[];
    [[NSUserDefaults standardUserDefaults] setObject:map forKey:kKeyCachedModels];
}

@end

@implementation LCMessage

+ (instancetype)messageWithRole:(NSString *)role text:(NSString *)text {
    LCMessage *m = [LCMessage new];
    m.messageId = [[NSUUID UUID] UUIDString];
    m.role = role ?: @"user";
    m.text = text ?: @"";
    m.thoughtText = @"";
    m.timestamp = [[NSDate date] timeIntervalSince1970];
    return m;
}

- (NSDictionary *)toJSON {
    NSMutableDictionary *d = [@{
        @"id": self.messageId ?: @"",
        @"role": self.role ?: @"user",
        @"text": self.text ?: @"",
        @"thoughtText": self.thoughtText ?: @"",
        @"timestamp": @(self.timestamp),
        @"isError": @(self.isError)
    } mutableCopy];
    if (self.imageBase64.length > 0) d[@"imageBase64"] = self.imageBase64;
    return d;
}

+ (instancetype)fromJSON:(NSDictionary *)dict {
    LCMessage *m = [LCMessage new];
    m.messageId = [dict[@"id"] isKindOfClass:NSString.class] ? dict[@"id"] : [[NSUUID UUID] UUIDString];
    m.role = [dict[@"role"] isKindOfClass:NSString.class] ? dict[@"role"] : @"user";
    m.text = [dict[@"text"] isKindOfClass:NSString.class] ? dict[@"text"] : @"";
    m.thoughtText = [dict[@"thoughtText"] isKindOfClass:NSString.class] ? dict[@"thoughtText"] : @"";
    m.imageBase64 = [dict[@"imageBase64"] isKindOfClass:NSString.class] ? dict[@"imageBase64"] : nil;
    m.timestamp = [dict[@"timestamp"] doubleValue];
    m.isError = [dict[@"isError"] boolValue];
    return m;
}

@end

@implementation LCConversation

+ (instancetype)newConversationWithProvider:(NSString *)providerId model:(NSString *)modelId {
    LCConversation *c = [LCConversation new];
    c.convId = [[NSUUID UUID] UUIDString];
    c.title = @"Đoạn chat mới";
    c.updatedAt = [[NSDate date] timeIntervalSince1970];
    c.providerId = providerId ?: @"gemini";
    c.modelId = modelId ?: @"gemini-4-hydrogen";
    c.messages = [NSMutableArray new];
    return c;
}

- (NSDictionary *)toJSON {
    NSMutableArray *msgs = [NSMutableArray arrayWithCapacity:self.messages.count];
    NSUInteger startImgKeep = self.messages.count > 6 ? self.messages.count - 6 : 0;
    for (NSUInteger i = 0; i < self.messages.count; i++) {
        LCMessage *m = self.messages[i];
        NSMutableDictionary *md = [[m toJSON] mutableCopy];
        if (i < startImgKeep) [md removeObjectForKey:@"imageBase64"];
        [msgs addObject:md];
    }
    return @{
        @"id": self.convId ?: @"",
        @"title": self.title ?: @"Đoạn chat mới",
        @"updatedAt": @(self.updatedAt),
        @"providerId": self.providerId ?: @"gemini",
        @"modelId": self.modelId ?: @"gemini-4-hydrogen",
        @"messages": msgs
    };
}

+ (instancetype)fromJSON:(NSDictionary *)dict {
    LCConversation *c = [LCConversation new];
    c.convId = [dict[@"id"] isKindOfClass:NSString.class] ? dict[@"id"] : [[NSUUID UUID] UUIDString];
    c.title = [dict[@"title"] isKindOfClass:NSString.class] ? dict[@"title"] : @"Đoạn chat";
    c.updatedAt = [dict[@"updatedAt"] doubleValue];
    c.providerId = [dict[@"providerId"] isKindOfClass:NSString.class] ? dict[@"providerId"] : @"gemini";
    c.modelId = [dict[@"modelId"] isKindOfClass:NSString.class] ? dict[@"modelId"] : @"gemini-4-hydrogen";
    c.messages = [NSMutableArray new];
    if ([dict[@"messages"] isKindOfClass:NSArray.class]) {
        for (NSDictionary *md in dict[@"messages"]) {
            if ([md isKindOfClass:NSDictionary.class]) [c.messages addObject:[LCMessage fromJSON:md]];
        }
    }
    return c;
}

@end

@implementation LCConversationStore {
    NSMutableArray<LCConversation *> *_items;
    LCConversation *_active;
}

+ (instancetype)shared {
    static LCConversationStore *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [LCConversationStore new];
    });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _items = [NSMutableArray new];
        [self load];
        if (_items.count == 0) {
            LCSettingsStore *st = [LCSettingsStore shared];
            LCConversation *c = [LCConversation newConversationWithProvider:st.providerId model:st.modelId];
            [_items addObject:c];
            _active = c;
            [self save];
        } else {
            _active = _items.firstObject;
        }
    }
    return self;
}

- (NSString *)storePath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"litechat_conversations.json"];
}

- (void)load {
    NSData *data = [NSData dataWithContentsOfFile:[self storePath]];
    if (!data) return;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:NSArray.class]) {
        for (NSDictionary *d in obj) {
            if ([d isKindOfClass:NSDictionary.class]) {
                [_items addObject:[LCConversation fromJSON:d]];
            }
        }
    }
}

- (void)save {
    [_items sortUsingComparator:^NSComparisonResult(LCConversation *a, LCConversation *b) {
        if (b.updatedAt > a.updatedAt) return NSOrderedDescending;
        if (b.updatedAt < a.updatedAt) return NSOrderedAscending;
        return NSOrderedSame;
    }];
    while (_items.count > 60) [_items removeLastObject];
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:_items.count];
    for (LCConversation *c in _items) [arr addObject:[c toJSON]];
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    if (data) [data writeToFile:[self storePath] atomically:YES];
}

- (NSArray<LCConversation *> *)conversations {
    return [_items copy];
}

- (LCConversation *)activeConversation {
    return _active;
}

- (void)setActiveConversation:(LCConversation *)conv {
    if (!conv) return;
    _active = conv;
    if (![_items containsObject:conv]) [_items insertObject:conv atIndex:0];
}

- (LCConversation *)createNewConversation {
    LCSettingsStore *st = [LCSettingsStore shared];
    LCConversation *c = [LCConversation newConversationWithProvider:st.providerId model:st.modelId];
    [_items insertObject:c atIndex:0];
    _active = c;
    [self save];
    return c;
}

- (void)deleteConversationAtIndex:(NSUInteger)index {
    if (index >= _items.count) return;
    LCConversation *removed = _items[index];
    [_items removeObjectAtIndex:index];
    if (_items.count == 0) {
        [self createNewConversation];
        return;
    }
    if (removed == _active) {
        _active = _items.firstObject;
    }
    [self save];
}

@end
