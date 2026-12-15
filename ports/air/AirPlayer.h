#import <UIKit/UIKit.h>
enum { HLE_QA_AUTO=1, HLE_QA_SKIP_TOGGLE, HLE_QA_CONFIRM, HLE_QA_CONTEXT_MENU, HLE_QA_SAVE,
       HLE_QA_LOAD, HLE_QA_RETURN_TITLE, HLE_QA_QUIT_GAME, HLE_QA_SKIP_OFF, HLE_QA_SETTINGS,
       HLE_QA_RES_UNSUPPORTED=-1 };
@interface AirPlayer : UIViewController
@property(nonatomic,copy) void (^finished)(void);
@property(nonatomic,copy) void (^refreshHUD)(void);
@property(nonatomic,readonly) BOOL skipping;
- (instancetype)initWithFolder:(NSURL *)root entry:(NSString *)entry saves:(NSURL *)saves
                         size:(NSInteger)size fps:(NSInteger)fps cacheMB:(int)cache;
+ (BOOL)supports:(int)action;
- (BOOL)action:(int)action;
- (void)checkpoint;
- (void)trim;
@end
