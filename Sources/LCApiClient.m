#import "LCApiClient.h"

@interface LCApiClient () <NSURLSessionDataDelegate>
@end

@implementation LCApiClient {
    NSURLSession *_streamSession;
    NSURLSessionDataTask *_activeTask;
    NSMutableData *_sseBuffer;
    NSMutableData *_errorBody;
    NSInteger _statusCode;
    BOOL _isGeminiStream;
    BOOL _completed;
    void (^_onThought)(NSString *);
    void (^_onText)(NSString *);
    void (^_onDone)(NSError * _Nullable);
}

+ (instancetype)shared {
    static LCApiClient *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [LCApiClient new];
    });
    return inst;
}

- (NSError *)errorWithCode:(NSInteger)code message:(NSString *)msg {
    return [NSError errorWithDomain:@"LiteChatAPI"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: msg ?: @"Unknown API error"}];
}

- (void)cancelCurrentRequest {
    NSURLSessionDataTask *task = _activeTask;
    if (task) [task cancel];
}

- (NSURLRequest *)buildRequestForConversation:(LCConversation *)conversation
                                     settings:(LCSettingsStore *)settings
                                     isGemini:(BOOL *)outIsGemini
                                        error:(NSError **)outError {
    LCProviderSpec *spec = [LCSettingsStore providerForId:settings.providerId];
    NSString *apiKey = [settings apiKeyForProvider:spec.providerId];
    NSString *baseURL = [settings effectiveBaseURLForProvider:spec.providerId];
    NSString *modelId = settings.modelId.length ? settings.modelId : spec.defaultModel;

    if (!spec.isGeminiNative && apiKey.length == 0 && ![spec.providerId isEqualToString:@"ollama"] && ![spec.providerId isEqualToString:@"custom"]) {
        if (outError) *outError = [self errorWithCode:401 message:@"Chưa nhập API Key trong Cài đặt."];
        return nil;
    }
    if (spec.isGeminiNative && apiKey.length == 0) {
        if (outError) *outError = [self errorWithCode:401 message:@"Chưa nhập Google AI Studio API Key trong Cài đặt."];
        return nil;
    }

    *outIsGemini = spec.isGeminiNative;

    // Limit context history sent to keep latency snappy on iOS 10-12 devices
    NSArray<LCMessage *> *allMsgs = conversation.messages;
    NSUInteger maxMsgs = 28;
    NSUInteger startIdx = allMsgs.count > maxMsgs ? allMsgs.count - maxMsgs : 0;

    if (spec.isGeminiNative) {
        NSString *escapedModel = [modelId stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
        NSString *escapedKey = [apiKey stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSString *urlStr = [NSString stringWithFormat:@"%@/models/%@:streamGenerateContent?alt=sse&key=%@", baseURL, escapedModel, escapedKey];
        NSURL *url = [NSURL URLWithString:urlStr];
        if (!url) {
            if (outError) *outError = [self errorWithCode:400 message:@"URL Gemini API không hợp lệ."];
            return nil;
        }

        NSString *lowerModel = [modelId lowercaseString];
        BOOL isGemini4 = [lowerModel hasPrefix:@"gemini-4"];
        BOOL isGemini3 = [lowerModel hasPrefix:@"gemini-3"];
        BOOL isGemma = [lowerModel hasPrefix:@"gemma-"];

        NSMutableArray *contents = [NSMutableArray new];
        NSString *sysPrompt = [settings.systemPrompt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        BOOL injectedSysForGemma = NO;

        for (NSUInteger i = startIdx; i < allMsgs.count; i++) {
            LCMessage *m = allMsgs[i];
            if (m.isError) continue;
            if (m.text.length == 0 && m.imageBase64.length == 0) continue;

            NSString *role = [m.role isEqualToString:@"assistant"] ? @"model" : @"user";
            NSMutableArray *parts = [NSMutableArray new];
            NSString *bodyText = m.text ?: @"";
            if (isGemma && !injectedSysForGemma && sysPrompt.length > 0 && [role isEqualToString:@"user"]) {
                bodyText = [NSString stringWithFormat:@"[System Instruction]\n%@\n\n[User]\n%@", sysPrompt, bodyText];
                injectedSysForGemma = YES;
            }
            if (bodyText.length > 0) {
                [parts addObject:@{@"text": bodyText}];
            }
            if (m.imageBase64.length > 0 && [role isEqualToString:@"user"]) {
                // Only attach image for recent 2 turns to avoid blowing payload size
                if (i + 3 >= allMsgs.count) {
                    [parts addObject:@{
                        @"inlineData": @{
                            @"mimeType": @"image/jpeg",
                            @"data": m.imageBase64
                        }
                    }];
                }
            }
            if (parts.count > 0) {
                [contents addObject:@{@"role": role, @"parts": parts}];
            }
        }

        NSMutableDictionary *payload = [NSMutableDictionary new];
        payload[@"contents"] = contents;
        if (!isGemma && sysPrompt.length > 0) {
            payload[@"system_instruction"] = @{@"parts": @[@{@"text": sysPrompt}]};
        }

        NSMutableDictionary *genConfig = [NSMutableDictionary new];
        genConfig[@"maxOutputTokens"] = @(8192);
        if (isGemini4 || isGemini3) {
            // Gemini 4 Hydrogen requires discrete thinkingLevel (LOW/MEDIUM/HIGH/XHIGH),
            // never thinkingBudget / MINIMAL, and rejects/ignores legacy temperature/topP/topK on Gemini 4.
            NSString *lvl = settings.thinkingLevel ?: @"HIGH";
            genConfig[@"thinkingConfig"] = @{
                @"thinkingLevel": lvl,
                @"includeThoughts": @(settings.showThinking)
            };
            if (!isGemini4) {
                genConfig[@"temperature"] = @(0.7);
            }
        } else {
            genConfig[@"temperature"] = @(0.7);
        }
        payload[@"generationConfig"] = genConfig;

        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:90.0];
        req.HTTPMethod = @"POST";
        [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
        return req;
    }

    // OpenAI-compatible Chat Completions SSE
    NSString *urlStr = [NSString stringWithFormat:@"%@/chat/completions", baseURL];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        if (outError) *outError = [self errorWithCode:400 message:@"Base URL OpenAI-compatible không hợp lệ."];
        return nil;
    }

    NSMutableArray *messages = [NSMutableArray new];
    NSString *sysPrompt = [settings.systemPrompt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (sysPrompt.length > 0) {
        [messages addObject:@{@"role": @"system", @"content": sysPrompt}];
    }
    for (NSUInteger i = startIdx; i < allMsgs.count; i++) {
        LCMessage *m = allMsgs[i];
        if (m.isError) continue;
        if (m.text.length == 0 && m.imageBase64.length == 0) continue;
        NSString *role = [m.role isEqualToString:@"assistant"] ? @"assistant" : @"user";
        if (m.imageBase64.length > 0 && [role isEqualToString:@"user"] && i + 3 >= allMsgs.count) {
            NSArray *contentArr = @[
                @{@"type": @"text", @"text": m.text.length ? m.text : @"Mô tả ảnh này."},
                @{@"type": @"image_url", @"image_url": @{@"url": [NSString stringWithFormat:@"data:image/jpeg;base64,%@", m.imageBase64]}}
            ];
            [messages addObject:@{@"role": role, @"content": contentArr}];
        } else {
            [messages addObject:@{@"role": role, @"content": m.text ?: @""}];
        }
    }

    NSDictionary *payload = @{
        @"model": modelId,
        @"messages": messages,
        @"stream": @YES
    };
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:90.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (apiKey.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", apiKey] forHTTPHeaderField:@"Authorization"];
    }
    if ([spec.providerId isEqualToString:@"openrouter"]) {
        [req setValue:@"LiteChat-iOS/2.0" forHTTPHeaderField:@"X-Title"];
    }
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    return req;
}

- (void)streamChatForConversation:(LCConversation *)conversation
                         settings:(LCSettingsStore *)settings
                    onThoughtDelta:(void (^)(NSString *delta))onThoughtDelta
                       onTextDelta:(void (^)(NSString *delta))onTextDelta
                      onCompletion:(void (^)(NSError * _Nullable error))onCompletion {
    NSURLSessionDataTask *prev = _activeTask;
    _activeTask = nil;
    _onThought = nil;
    _onText = nil;
    _onDone = nil;
    if (prev) [prev cancel];

    BOOL isGemini = NO;
    NSError *buildErr = nil;
    NSURLRequest *req = [self buildRequestForConversation:conversation settings:settings isGemini:&isGemini error:&buildErr];
    if (!req) {
        if (onCompletion) dispatch_async(dispatch_get_main_queue(), ^{ onCompletion(buildErr); });
        return;
    }

    if (!_streamSession) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 90.0;
        cfg.timeoutIntervalForResource = 300.0;
        _streamSession = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    }

    _sseBuffer = [NSMutableData new];
    _errorBody = [NSMutableData new];
    _statusCode = 0;
    _isGeminiStream = isGemini;
    _completed = NO;
    _onThought = [onThoughtDelta copy];
    _onText = [onTextDelta copy];
    _onDone = [onCompletion copy];

    _activeTask = [_streamSession dataTaskWithRequest:req];
    [_activeTask resume];
}

#pragma mark - NSURLSessionDataDelegate

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    (void)session;
    if (dataTask == _activeTask && [response isKindOfClass:NSHTTPURLResponse.class]) {
        _statusCode = [(NSHTTPURLResponse *)response statusCode];
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    (void)session;
    if (dataTask != _activeTask) return;
    if (_statusCode >= 400) {
        if (_errorBody.length < 32768) [_errorBody appendData:data];
        return;
    }

    [_sseBuffer appendData:data];

    // Parse complete newline-delimited SSE lines incrementally
    while (YES) {
        const uint8_t *bytes = (const uint8_t *)_sseBuffer.bytes;
        NSUInteger len = _sseBuffer.length;
        NSInteger nlIdx = -1;
        for (NSUInteger i = 0; i < len; i++) {
            if (bytes[i] == '\n') {
                nlIdx = (NSInteger)i;
                break;
            }
        }
        if (nlIdx < 0) break;

        NSData *lineData = [_sseBuffer subdataWithRange:NSMakeRange(0, (NSUInteger)nlIdx)];
        [_sseBuffer replaceBytesInRange:NSMakeRange(0, (NSUInteger)nlIdx + 1) withBytes:NULL length:0];

        NSString *line = [[NSString alloc] initWithData:lineData encoding:NSUTF8StringEncoding];
        if (!line) continue;
        line = [line stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\r "]];
        if (![line hasPrefix:@"data:"]) continue;

        NSString *jsonStr = [[line substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (jsonStr.length == 0 || [jsonStr isEqualToString:@"[DONE]"]) continue;

        NSData *jsonData = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
        if (!jsonData) continue;
        NSDictionary *obj = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil];
        if (![obj isKindOfClass:NSDictionary.class]) continue;

        [self handleSSEPayload:obj];
    }
}

- (void)handleSSEPayload:(NSDictionary *)obj {
    if (_isGeminiStream) {
        NSArray *candidates = obj[@"candidates"];
        if (![candidates isKindOfClass:NSArray.class] || candidates.count == 0) return;
        NSDictionary *c0 = candidates.firstObject;
        if (![c0 isKindOfClass:NSDictionary.class]) return;
        NSDictionary *content = c0[@"content"];
        if (![content isKindOfClass:NSDictionary.class]) return;
        NSArray *parts = content[@"parts"];
        if (![parts isKindOfClass:NSArray.class]) return;

        for (NSDictionary *part in parts) {
            if (![part isKindOfClass:NSDictionary.class]) continue;
            NSString *txt = part[@"text"];
            if (![txt isKindOfClass:NSString.class] || txt.length == 0) continue;
            if ([part[@"thought"] boolValue]) {
                if (_onThought) {
                    void (^cb)(NSString *) = _onThought;
                    dispatch_async(dispatch_get_main_queue(), ^{ cb(txt); });
                }
            } else {
                if (_onText) {
                    void (^cb)(NSString *) = _onText;
                    dispatch_async(dispatch_get_main_queue(), ^{ cb(txt); });
                }
            }
        }
        return;
    }

    // OpenAI-compatible SSE delta
    NSArray *choices = obj[@"choices"];
    if (![choices isKindOfClass:NSArray.class] || choices.count == 0) return;
    NSDictionary *c0 = choices.firstObject;
    if (![c0 isKindOfClass:NSDictionary.class]) return;
    NSDictionary *delta = c0[@"delta"];
    if (![delta isKindOfClass:NSDictionary.class]) return;

    NSString *reasoning = delta[@"reasoning_content"];
    if ([reasoning isKindOfClass:NSString.class] && reasoning.length > 0 && _onThought) {
        void (^cb)(NSString *) = _onThought;
        dispatch_async(dispatch_get_main_queue(), ^{ cb(reasoning); });
    }
    NSString *text = delta[@"content"];
    if ([text isKindOfClass:NSString.class] && text.length > 0 && _onText) {
        void (^cb)(NSString *) = _onText;
        dispatch_async(dispatch_get_main_queue(), ^{ cb(text); });
    }
}

- (NSString *)parseApiErrorMessage {
    if (_errorBody.length > 0) {
        id json = [NSJSONSerialization JSONObjectWithData:_errorBody options:0 error:nil];
        if ([json isKindOfClass:NSDictionary.class]) {
            NSDictionary *errObj = json[@"error"];
            if ([errObj isKindOfClass:NSDictionary.class] && [errObj[@"message"] isKindOfClass:NSString.class]) {
                return errObj[@"message"];
            }
            if ([json[@"message"] isKindOfClass:NSString.class]) {
                return json[@"message"];
            }
        }
        NSString *raw = [[NSString alloc] initWithData:_errorBody encoding:NSUTF8StringEncoding];
        if (raw.length > 0) {
            return raw.length > 260 ? [raw substringToIndex:260] : raw;
        }
    }
    if (_statusCode == 429) return @"HTTP 429: Vượt giới hạn Free Tier (RPM/RPD), chờ một lát rồi thử lại.";
    if (_statusCode == 401 || _statusCode == 403) return [NSString stringWithFormat:@"HTTP %ld: API Key không hợp lệ hoặc bị từ chối.", (long)_statusCode];
    return [NSString stringWithFormat:@"HTTP %ld", (long)_statusCode];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(nullable NSError *)error {
    (void)session;
    if (task != _activeTask) return;
    _activeTask = nil;
    if (_completed) return;
    _completed = YES;

    NSError *finalErr = error;
    if (finalErr && [finalErr.domain isEqualToString:NSURLErrorDomain] && finalErr.code == NSURLErrorCancelled) {
        finalErr = nil; // user pressed Stop intentionally
    } else if (!finalErr && _statusCode >= 400) {
        NSString *msg = [self parseApiErrorMessage];
        finalErr = [self errorWithCode:_statusCode message:msg];
    }

    void (^done)(NSError * _Nullable) = _onDone;
    _onThought = nil;
    _onText = nil;
    _onDone = nil;
    if (done) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(finalErr); });
    }
}

#pragma mark - Live Model List & Connection Check

- (void)fetchModelsForSettings:(LCSettingsStore *)settings
                    completion:(void (^)(NSArray<NSString *> * _Nullable models, NSError * _Nullable error))completion {
    LCProviderSpec *spec = [LCSettingsStore providerForId:settings.providerId];
    NSString *apiKey = [settings apiKeyForProvider:spec.providerId];
    NSString *baseURL = [settings effectiveBaseURLForProvider:spec.providerId];

    NSURL *url = nil;
    NSMutableURLRequest *req = nil;
    if (spec.isGeminiNative) {
        if (apiKey.length == 0) {
            if (completion) dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, [self errorWithCode:401 message:@"Cần nhập API Key trước khi tải danh sách model."]);
            });
            return;
        }
        NSString *escapedKey = [apiKey stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/models?key=%@&pageSize=100", baseURL, escapedKey]];
        req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
    } else {
        url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/models", baseURL]];
        req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
        if (apiKey.length > 0) {
            [req setValue:[NSString stringWithFormat:@"Bearer %@", apiKey] forHTTPHeaderField:@"Authorization"];
        }
    }

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, error ?: [self errorWithCode:-1 message:@"Không kết nối được server"]);
            });
            return;
        }
        NSInteger code = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 200;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (code >= 400 || ![obj isKindOfClass:NSDictionary.class]) {
            NSString *msg = [NSString stringWithFormat:@"HTTP %ld", (long)code];
            if ([obj isKindOfClass:NSDictionary.class]) {
                id errObj = obj[@"error"];
                if ([errObj isKindOfClass:NSDictionary.class] && [errObj[@"message"] isKindOfClass:NSString.class]) {
                    msg = errObj[@"message"];
                } else if ([errObj isKindOfClass:NSString.class]) {
                    msg = errObj;
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, [self errorWithCode:code message:msg]);
            });
            return;
        }

        NSMutableArray<NSString *> *ids = [NSMutableArray new];
        if (spec.isGeminiNative) {
            NSArray *models = obj[@"models"];
            if ([models isKindOfClass:NSArray.class]) {
                for (NSDictionary *m in models) {
                    if (![m isKindOfClass:NSDictionary.class]) continue;
                    NSArray *methods = m[@"supportedGenerationMethods"];
                    if ([methods isKindOfClass:NSArray.class] && ![methods containsObject:@"generateContent"]) continue;
                    NSString *name = m[@"name"];
                    if (![name isKindOfClass:NSString.class]) continue;
                    if ([name hasPrefix:@"models/"]) name = [name substringFromIndex:7];
                    NSString *lower = [name lowercaseString];
                    if ([lower containsString:@"embedding"] || [lower containsString:@"imagen"] || [lower containsString:@"veo"] || [lower containsString:@"aqa"]) continue;
                    [ids addObject:name];
                }
            }
            [ids sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                int (^rank)(NSString *) = ^int(NSString *s) {
                    NSString *l = [s lowercaseString];
                    if ([l containsString:@"hydrogen"]) return 0;
                    if ([l hasPrefix:@"gemini-4"]) return 1;
                    if ([l hasPrefix:@"gemini-3"]) return 2;
                    if ([l hasPrefix:@"gemma-4"]) return 3;
                    if ([l hasPrefix:@"gemini-2.5"]) return 4;
                    return 5;
                };
                int ra = rank(a), rb = rank(b);
                if (ra != rb) return ra < rb ? NSOrderedAscending : NSOrderedDescending;
                return [a compare:b];
            }];
        } else {
            NSArray *dataArr = obj[@"data"];
            if ([dataArr isKindOfClass:NSArray.class]) {
                for (NSDictionary *m in dataArr) {
                    if ([m isKindOfClass:NSDictionary.class] && [m[@"id"] isKindOfClass:NSString.class]) {
                        [ids addObject:m[@"id"]];
                    }
                }
            }
            [ids sortUsingSelector:@selector(compare:)];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            completion(ids, nil);
        });
    }];
    [t resume];
}

- (void)testConnectionWithSettings:(LCSettingsStore *)settings
                        completion:(void (^)(BOOL ok, NSString *detail))completion {
    [self fetchModelsForSettings:settings completion:^(NSArray<NSString *> * _Nullable models, NSError * _Nullable error) {
        if (error) {
            if (completion) completion(NO, error.localizedDescription);
            return;
        }
        BOOL hasSelected = [models containsObject:settings.modelId];
        NSString *msg = hasSelected
            ? [NSString stringWithFormat:@"Kết nối OK (%lu model khả dụng, %@ sẵn sàng).", (unsigned long)models.count, settings.modelId]
            : [NSString stringWithFormat:@"Kết nối OK (%lu model khả dụng).", (unsigned long)models.count];
        if (completion) completion(YES, msg);
    }];
}

@end
