#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LCProviderSpec : NSObject
@property(nonatomic, copy) NSString *providerId;
@property(nonatomic, copy) NSString *displayName;
@property(nonatomic, copy) NSString *defaultBaseURL;
@property(nonatomic, copy) NSString *defaultModel;
@property(nonatomic, assign) BOOL isGeminiNative;
@property(nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *presetModels;
@end

@interface LCSettingsStore : NSObject
+ (instancetype)shared;
+ (NSArray<LCProviderSpec *> *)allProviders;
+ (LCProviderSpec *)providerForId:(NSString *)providerId;

@property(nonatomic, copy) NSString *providerId;
@property(nonatomic, copy) NSString *modelId;
@property(nonatomic, copy) NSString *thinkingLevel; // LOW, MEDIUM, HIGH, XHIGH
@property(nonatomic, assign) BOOL showThinking;
@property(nonatomic, copy) NSString *systemPrompt;

- (NSString *)apiKeyForProvider:(NSString *)providerId;
- (void)setApiKey:(NSString *)apiKey forProvider:(NSString *)providerId;
- (NSString *)effectiveBaseURLForProvider:(NSString *)providerId;
- (void)setCustomBaseURL:(NSString *)url forProvider:(NSString *)providerId;
- (NSArray<NSString *> *)cachedModelsForProvider:(NSString *)providerId;
- (void)setCachedModels:(NSArray<NSString *> *)models forProvider:(NSString *)providerId;
@end

@interface LCMessage : NSObject
@property(nonatomic, copy) NSString *messageId;
@property(nonatomic, copy) NSString *role; // @"user" or @"assistant"
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSString *thoughtText;
@property(nonatomic, copy, nullable) NSString *imageBase64;
@property(nonatomic, assign) NSTimeInterval timestamp;
@property(nonatomic, assign) BOOL isError;
@property(nonatomic, assign) BOOL thoughtExpanded;

+ (instancetype)messageWithRole:(NSString *)role text:(NSString *)text;
- (NSDictionary *)toJSON;
+ (instancetype)fromJSON:(NSDictionary *)dict;
@end

@interface LCConversation : NSObject
@property(nonatomic, copy) NSString *convId;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, assign) NSTimeInterval updatedAt;
@property(nonatomic, copy) NSString *providerId;
@property(nonatomic, copy) NSString *modelId;
@property(nonatomic, strong) NSMutableArray<LCMessage *> *messages;

+ (instancetype)newConversationWithProvider:(NSString *)providerId model:(NSString *)modelId;
- (NSDictionary *)toJSON;
+ (instancetype)fromJSON:(NSDictionary *)dict;
@end

@interface LCConversationStore : NSObject
+ (instancetype)shared;
- (NSArray<LCConversation *> *)conversations;
- (LCConversation *)activeConversation;
- (void)setActiveConversation:(LCConversation *)conv;
- (LCConversation *)createNewConversation;
- (void)deleteConversationAtIndex:(NSUInteger)index;
- (void)save;
@end

NS_ASSUME_NONNULL_END
