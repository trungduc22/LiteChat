#import <Foundation/Foundation.h>
#import "LCModels.h"

NS_ASSUME_NONNULL_BEGIN

@interface LCApiClient : NSObject

+ (instancetype)shared;

- (void)streamChatForConversation:(LCConversation *)conversation
                         settings:(LCSettingsStore *)settings
                    onThoughtDelta:(void (^)(NSString *delta))onThoughtDelta
                       onTextDelta:(void (^)(NSString *delta))onTextDelta
                      onCompletion:(void (^)(NSError * _Nullable error))onCompletion;

- (void)cancelCurrentRequest;

- (void)fetchModelsForSettings:(LCSettingsStore *)settings
                    completion:(void (^)(NSArray<NSString *> * _Nullable models, NSError * _Nullable error))completion;

- (void)testConnectionWithSettings:(LCSettingsStore *)settings
                        completion:(void (^)(BOOL ok, NSString *detail))completion;

@end

NS_ASSUME_NONNULL_END
