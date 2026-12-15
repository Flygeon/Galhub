#import "AirPlayer.h"
#import "air.h"
#import "generated_ux_config.h"
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <QuartzCore/QuartzCore.h>

@interface AirLayer : NSObject
@property(nonatomic,strong) UIImage *image;
@property(nonatomic) CGPoint origin;
@end
@implementation AirLayer
@end

@interface AirPlayer ()
@property(nonatomic,readwrite) BOOL skipping;
@end
@implementation AirPlayer {
    Air *_game;
    NSURL *_root, *_saves;
    NSInteger _zoom, _lang, _fps;
    NSCache<NSNumber *,AirLayer *> *_cache;
    UIView *_scene, *_panel;
    UIImageView *_back, *_left, *_right;
    UILabel *_speaker, *_line, *_status;
    UIStackView *_options;
    NSMutableArray<NSString *> *_history;
    NSMutableArray<NSNumber *> *_soundIDs;
    NSMutableDictionary<NSNumber *, AVAudioPlayer *> *_sound;
    int _revision[4];
    dispatch_queue_t _decoder;
    AVPlayerViewController *_film;
    NSTimer *_timer;
    BOOL _automatic, _started, _leaving, _busy;
    NSInteger _lastBack;
    NSInteger _actors[2];
    CGRect _positions[2];
}
- (instancetype)initWithFolder:(NSURL *)root entry:(NSString *)entry saves:(NSURL *)saves
                         size:(NSInteger)size fps:(NSInteger)fps cacheMB:(int)cache {
    if (!(self=[super init])) return nil;
    if (![entry isEqualToString:@"AIR.exe"] || ![NSFileManager.defaultManager fileExistsAtPath:[root URLByAppendingPathComponent:entry].path]) return nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:saves withIntermediateDirectories:YES attributes:nil error:nil]) return nil;
    _game=air_open(root.fileSystemRepresentation);
    if (!_game) return nil;
    _root=root; _saves=saves; _zoom=size; _fps=fps;
    _cache=[NSCache new]; _cache.totalCostLimit=(NSUInteger)cache*1024*1024;
    _history=[NSMutableArray array]; _sound=[NSMutableDictionary dictionary]; _soundIDs=[@[@0,@0,@0,@0] mutableCopy];
    _decoder=dispatch_queue_create("air.audio.decode",DISPATCH_QUEUE_SERIAL);
    NSNumber *saved=[NSUserDefaults.standardUserDefaults objectForKey:@"air.language"];
    _lang=(saved && saved.unsignedIntegerValue<3)?saved.integerValue:2;
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self]; [_timer invalidate];
    air_close(_game);
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (UILabel *)label:(CGFloat)size {
    UILabel *l=[UILabel new]; l.textColor=UIColor.whiteColor;
    l.font=[UIFont systemFontOfSize:size weight:UIFontWeightMedium];l.numberOfLines=0;
    l.adjustsFontSizeToFitWidth=YES;l.minimumScaleFactor=.66;
    return l;
}
- (void)viewDidLoad {
    [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
    _scene=[UIView new];_scene.clipsToBounds=YES;[self.view addSubview:_scene];
    _back=[UIImageView new];_back.contentMode=UIViewContentModeScaleAspectFill;
    _left=[UIImageView new];_right=[UIImageView new];
    for (UIView *v in @[_back,_left,_right]) [_scene addSubview:v];
    _panel=[UIView new];_panel.backgroundColor=[UIColor colorWithRed:.032 green:.089 blue:.165 alpha:.82];
    _panel.layer.cornerRadius=14;_panel.layer.borderWidth=.75;_panel.layer.borderColor=[UIColor colorWithWhite:1 alpha:.35].CGColor;
    [_scene addSubview:_panel];_speaker=[self label:15];_speaker.textColor=[UIColor colorWithRed:.64 green:.91 blue:1 alpha:1];
    _line=[self label:20];[_panel addSubview:_line];[_panel addSubview:_speaker];
    _status=[self label:12];_status.textColor=[UIColor colorWithWhite:1 alpha:.9];_status.shadowColor=UIColor.blackColor;[_scene addSubview:_status];
    _options=[UIStackView new];_options.axis=UILayoutConstraintAxisVertical;_options.spacing=8;
    _options.distribution=UIStackViewDistributionFillEqually;[_scene addSubview:_options];
    UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)];
    UITapGestureRecognizer *two=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(context:)];
    two.numberOfTouchesRequired=2;[tap requireGestureRecognizerToFail:two];
    UILongPressGestureRecognizer *hold=[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(context:)];
    [tap requireGestureRecognizerToFail:hold];
    for (UIGestureRecognizer *gr in @[tap,two,hold]) {_scene.userInteractionEnabled=YES;gr.cancelsTouchesInView=NO;[_scene addGestureRecognizer:gr];}
    for (NSNumber *value in @[@(UISwipeGestureRecognizerDirectionLeft),@(UISwipeGestureRecognizerDirectionRight),@(UISwipeGestureRecognizerDirectionUp),@(UISwipeGestureRecognizerDirectionDown)]) {
        UISwipeGestureRecognizer *swipe=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
        swipe.direction=value.unsignedIntegerValue;[tap requireGestureRecognizerToFail:swipe];[_scene addGestureRecognizer:swipe];
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pauseSession) name:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resumeSession) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self titleScreen];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];CGRect r=self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat scale=MIN(r.size.width/1280,r.size.height/720);if(scale<=0)return;
    CGFloat w=1280*scale,h=720*scale;
    _scene.frame=CGRectMake(CGRectGetMidX(r)-w/2,CGRectGetMidY(r)-h/2,w,h);_back.frame=_scene.bounds;
    for(int k=0;k<2;k++){
        CGRect p=_positions[k];(k?_right:_left).frame=CGRectMake(p.origin.x*scale,p.origin.y*scale,p.size.width*scale,p.size.height*scale);
    }
    CGFloat box=MAX(102,h*.29);_panel.frame=CGRectMake(w*.045,h-box-10,w*.91,box);
    CGFloat pad=MAX(14,w*.025);_speaker.frame=CGRectMake(pad,7,w*.91-2*pad,22);
    _line.font=[UIFont systemFontOfSize:MAX(16,MIN(27,scale*32))*_zoom/100.0 weight:UIFontWeightMedium];
    CGFloat top=_speaker.text.length?26:5;_line.frame=CGRectMake(pad,top,w*.91-2*pad,box-top-6);
    _status.frame=CGRectMake(14,5,w*.6,25);
    CGFloat n=_options.arrangedSubviews.count,oh=MIN(h-46,n*MIN(54,MAX(36,h*.123))+MAX(0,n-1)*8);
    CGFloat ow=MIN(440,w*.74);_options.frame=CGRectMake((w-ow)/2,(h-oh)/2+6,ow,MAX(0,oh));
}
- (AirLayer *)art:(int)asset {
    if(asset<=0||asset>=65000)return nil;
    AirLayer *layer=[_cache objectForKey:@(asset)]; if(layer)return layer;
    AirImage im;if(!air_image(_game,asset,&im)){_status.text=[NSString stringWithFormat:@"图像 %d 读取失败",asset];return nil;}
    size_t bytes=(size_t)im.width*im.height*4;
    NSData *pixels=[NSData dataWithBytesNoCopy:im.rgba length:bytes freeWhenDone:YES];
    CGDataProviderRef provider=CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGImageRef cg=CGImageCreate(im.width,im.height,8,32,im.width*4,space,kCGImageAlphaLast|kCGBitmapByteOrder32Big,provider,NULL,true,kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);CGDataProviderRelease(provider); if(!cg)return nil;
    layer=[AirLayer new];layer.image=[UIImage imageWithCGImage:cg];CGImageRelease(cg);
    layer.origin=CGPointMake(im.left-im.anchorX,im.top-im.anchorY);
    [_cache setObject:layer forKey:@(asset) cost:bytes];return layer;
}
- (void)trim { [_cache removeAllObjects]; if (_history.count>20)[_history removeObjectsInRange:NSMakeRange(0,_history.count-20)]; }
- (void)removeButtons {
    for(UIView *v in _options.arrangedSubviews.copy){[_options removeArrangedSubview:v];[v removeFromSuperview];}
}
- (void)button:(NSString *)text tag:(NSInteger)tag {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];b.tag=tag;
    b.backgroundColor=[UIColor colorWithRed:.03 green:.14 blue:.23 alpha:.86];b.layer.cornerRadius=10;
    b.layer.borderWidth=1;b.layer.borderColor=[UIColor colorWithWhite:1 alpha:.54].CGColor;
    b.titleLabel.font=[UIFont systemFontOfSize:17 weight:UIFontWeightMedium];b.titleLabel.adjustsFontSizeToFitWidth=YES;
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];[b setTitle:text forState:UIControlStateNormal];
    [b addTarget:self action:@selector(pressed:) forControlEvents:UIControlEventTouchUpInside];[_options addArrangedSubview:b];
}
- (void)pressed:(UIButton *)b {
    if(_started){if(air_frame(_game)->kind==AIR_CHOICE)[self advance:(int)b.tag];return;}
    if(b.tag==-1){[self slots:NO];return;} if(b.tag==-2){[self settings];return;}
    if(b.tag==-3){[self action:HLE_QA_QUIT_GAME];return;}
    if(b.tag==-4){[self chapters];return;}
    [self startScene:(int)b.tag];
}
- (void)startScene:(int)chapter {
    [_history removeAllObjects];_started=YES;_lastBack=-1;_actors[0]=_actors[1]=-1;
    air_start(_game,chapter,(int)_lang);[self showFrame];
}
- (void)titleScreen {
    [self stopAdvance];[self stopSounds];_started=NO;[self removeButtons];
    _back.image=[self art:122].image;_back.backgroundColor=UIColor.blackColor;_left.image=_right.image=nil;_panel.hidden=YES;
    _status.text=@"A I R     /     夏日手账";
    [self button:@"新游戏  ·  DREAM" tag:170];[self button:@"继续游戏" tag:-1];
    [self button:@"章节选择" tag:-4];[self button:@"语言与字号" tag:-2];[self button:@"返回启动器" tag:-3];
    [self.view setNeedsLayout];
}
- (void)playSound:(int)ident channel:(int)ch loop:(BOOL)loop {
    if(loop && [_soundIDs[ch] intValue]==ident)return;
    int ticket=++_revision[ch];[_sound[@(ch)] stop];[_sound removeObjectForKey:@(ch)];_soundIDs[ch]=@(ident);
    if(!ident||(_skipping&&!loop))return;
    dispatch_async(_decoder,^{ @autoreleasepool {
        size_t count=0;unsigned char *wav=air_wave(self->_game,ident,&count);
        NSData *pcm=wav?[NSData dataWithBytesNoCopy:wav length:count freeWhenDone:YES]:nil;
        dispatch_async(dispatch_get_main_queue(),^{
            if(self->_revision[ch]!=ticket||self->_leaving)return;
            AVAudioPlayer *ap=pcm?[[AVAudioPlayer alloc] initWithData:pcm error:nil]:nil;
            if(!ap){self->_soundIDs[ch]=@0; self->_status.text=[NSString stringWithFormat:@"音频 %d 解码失败",ident];return;}
            ap.volume=ch==1?.58:ch==2?.56:1;ap.numberOfLoops=loop?-1:0;self->_sound[@(ch)]=ap;
            if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive && !self->_film)[ap play];
        });
    }});
}
- (void)stopSounds {for(int n=0;n<4;n++)[self playSound:0 channel:n loop:NO];}
- (void)pauseSession {
    [self stopAdvance];[self checkpoint];for(AVAudioPlayer *a in _sound.allValues)[a pause];[_film.player pause];
}
- (void)resumeSession {
    if(_leaving)return;
    if(_film){[_film.player play];return;}
    for(NSNumber *k in _sound){AVAudioPlayer *a=_sound[k];if(a.currentTime>0||a.numberOfLoops<0)[a play];}
}
- (void)showFrame {
    const AirFrame *f=air_frame(_game);
    if(f->kind<=0){NSString *reason=f->kind<0?@(f->text):@"本段已结束，可从章节选择进入其他篇章。";[self titleScreen];[self message:reason];return;}
    if(f->kind==AIR_MOVIE){[self movie:@(f->text)];return;}
    [self removeButtons];_panel.hidden=f->kind==AIR_CHOICE||f->kind==AIR_CARD;
    _status.text=[NSString stringWithFormat:@"AIR    ·    %03d   %@",f->scene,_skipping?@"快进":_automatic?@"自动":@""];
    if(_lastBack!=f->bg){
        _lastBack=f->bg;UIImage *picture=[self art:f->bg].image;
        void (^update)(void)=^{ self->_back.image=picture;self->_back.backgroundColor=f->bg==65000?UIColor.whiteColor:UIColor.blackColor; };
        if(_skipping||!f->frames||UIAccessibilityIsReduceMotionEnabled())update();
        else [UIView transitionWithView:_back duration:MIN(1.5,round(f->frames*_fps/60.0)/_fps) options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionAllowUserInteraction animations:update completion:nil];
    }
    for(int k=0;k<2;k++){
        AirLayer *a=[self art:f->sprite[k]];UIImageView *image=k?_right:_left;
        if(_actors[k]!=f->sprite[k]){image.image=a.image;_actors[k]=f->sprite[k];}
        _positions[k]=CGRectMake(f->x[k]+a.origin.x,f->y[k]+a.origin.y,a.image.size.width,a.image.size.height);
    }
    [self playSound:f->music channel:1 loop:YES];[self playSound:f->loop channel:2 loop:YES];
    if(f->effect)[self playSound:f->effect channel:3 loop:NO];[self playSound:f->voice channel:0 loop:NO];
    NSString *text=[@(f->text) stringByReplacingOccurrencesOfString:@"$n" withString:@"\n"];
    text=[text stringByReplacingOccurrencesOfString:@"$w" withString:@""];
    if(f->kind==AIR_CHOICE){
        [self stopAdvance];int index=0;
        for(NSString *s in [text componentsSeparatedByString:@"$d"])[self button:s tag:index++];
    }else{
        _speaker.text=@"";
        if([text hasPrefix:@"@"]){NSRange r=[text rangeOfString:@"@" options:0 range:NSMakeRange(1,text.length-1)];
            if(r.location!=NSNotFound){_speaker.text=[text substringWithRange:NSMakeRange(1,r.location-1)];text=[text substringFromIndex:r.location+1];}}
        _line.text=text;_line.textAlignment=f->kind==AIR_CARD?NSTextAlignmentCenter:NSTextAlignmentLeft;
        NSString *record=[NSString stringWithFormat:@"%@  %@",_speaker.text,text];
        if(![_history.lastObject isEqual:record])[_history addObject:record];if(_history.count>120)[_history removeObjectAtIndex:0];
    }
    [self.view setNeedsLayout];[self schedule];
}
- (void)movie:(NSString *)name {
    [self stopAdvance];[self stopSounds];
    NSString *path=[NSString stringWithFormat:@"files/movie/%@%@.mp4",name,(@[@"",@"_EN",@"_ZC"])[_lang]];
    NSURL *url=[_root URLByAppendingPathComponent:path];
    if(![NSFileManager.defaultManager fileExistsAtPath:url.path]){[self movieUnavailable];return;}
    _film=[AVPlayerViewController new];_film.player=[AVPlayer playerWithURL:url];_film.modalPresentationStyle=UIModalPresentationFullScreen;
    _film.showsPlaybackControls=NO;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(movieEnd:) name:AVPlayerItemDidPlayToEndTimeNotification object:_film.player.currentItem];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(movieError:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:_film.player.currentItem];
    UIButton *skip=[UIButton buttonWithType:UIButtonTypeSystem];[skip setTitle:@"跳过影片" forState:UIControlStateNormal];
    [skip setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];skip.backgroundColor=[UIColor colorWithWhite:0 alpha:.42];skip.layer.cornerRadius=8;
    [skip addTarget:self action:@selector(movieEnd:) forControlEvents:UIControlEventTouchUpInside];
    UIView *overlay=_film.contentOverlayView;skip.frame=CGRectMake(36,24,96,40);[overlay addSubview:skip];
    [self presentViewController:_film animated:NO completion:^{[self->_film.player play];}];
}
- (void)movieUnavailable {
    UIAlertController *a=[self alert:@"影片不可用" note:@"请导入附带 MP4 的本地离线包，或选择跳过当前影片。"];
    [self item:a title:@"跳过本段" then:^{[self advance:-1];}];[self item:a title:@"返回标题" then:^{[self titleScreen];}];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)movieError:(id)sender {[self closeMovie:YES];}
- (void)movieEnd:(id)sender {[self closeMovie:NO];}
- (void)closeMovie:(BOOL)failed {
    if(!_film||_busy)return;_busy=YES;
    [NSNotificationCenter.defaultCenter removeObserver:self name:nil object:_film.player.currentItem];[_film.player pause];
    [self dismissViewControllerAnimated:NO completion:^{self->_film=nil;self->_busy=NO;if(failed)[self movieUnavailable];else [self advance:-1];}];
}
- (void)advance:(int)choice {
    if(!_started||_busy||_film||_leaving||self.presentedViewController)return;
    if(air_frame(_game)->kind==AIR_CHOICE && choice<0)return;
    air_step(_game,choice);[self showFrame];
}
- (void)schedule {
    [_timer invalidate];_timer=nil;
    if(!_started||(!_automatic&&!_skipping)||air_frame(_game)->kind==AIR_CHOICE||_film)return;
    __weak AirPlayer *weakSelf=self;
    NSTimeInterval wait=_skipping?3.0/_fps:MAX(1.75,_line.text.length*.085);
    _timer=[NSTimer scheduledTimerWithTimeInterval:wait repeats:NO block:^(NSTimer *t){
        AirPlayer *strong=weakSelf;if(!strong)return;
        if(strong->_automatic && strong->_sound[@0].playing)[strong schedule];else [strong advance:-1];
    }];
}
- (void)stopAdvance { _automatic=NO;_skipping=NO;[_timer invalidate];_timer=nil;if(self.refreshHUD)self.refreshHUD(); }
- (void)tap:(UITapGestureRecognizer *)tap {
    if (!_started || air_frame(_game)->kind==AIR_CHOICE || CGRectContainsPoint(_options.frame,[tap locationInView:_scene])&&_options.arrangedSubviews.count)return;
    if(_panel.hidden&&air_frame(_game)->kind!=AIR_CARD){_panel.hidden=NO;return;}[self action:HLE_QA_CONFIRM];
}
- (void)context:(UIGestureRecognizer *)gr {
    if(([gr isKindOfClass:UILongPressGestureRecognizer.class] && gr.state==UIGestureRecognizerStateBegan)||
       ([gr isKindOfClass:UITapGestureRecognizer.class] && gr.state==UIGestureRecognizerStateEnded))[self action:HLE_QA_CONTEXT_MENU];
}
- (void)swipe:(UISwipeGestureRecognizer *)gr {
    if(gr.direction==UISwipeGestureRecognizerDirectionLeft)[self action:GP_UX_SWIPE_LEFT_ACTION];
    else if(gr.direction==UISwipeGestureRecognizerDirectionRight)[self action:GP_UX_SWIPE_RIGHT_ACTION];
    else if(gr.direction==UISwipeGestureRecognizerDirectionUp){[self stopAdvance];[self message:[[_history subarrayWithRange:NSMakeRange(_history.count-MIN(_history.count,12),MIN(_history.count,12))] componentsJoinedByString:@"\n\n"]];}
    else if(_started&&air_frame(_game)->kind==AIR_TEXT)_panel.hidden=!_panel.hidden;
}
- (UIAlertController *)alert:(NSString *)title note:(NSString *)note {
    return [UIAlertController alertControllerWithTitle:title message:note preferredStyle:UIAlertControllerStyleAlert];
}
- (void)item:(UIAlertController *)a title:(NSString *)name then:(void (^)(void))block {
    __weak UIAlertController *alert=a;
    [a addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        if(!block)return;
        id<UIViewControllerTransitionCoordinator> transition=alert.transitionCoordinator;
        if(![transition animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> c){block();}])
            dispatch_async(dispatch_get_main_queue(),block);
    }]];
}
- (void)display:(UIAlertController *)a {
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)message:(NSString *)msg {
    UIAlertController *a=[self alert:@"AIR" note:msg];[self item:a title:@"好" then:nil];[self presentViewController:a animated:YES completion:nil];
}
- (void)settings {
    [self stopAdvance];UIAlertController *a=[self alert:@"语言与字号" note:@"三种语言均来自同一份游戏脚本。"];
    NSArray *langs=@[@"日本語",@"English",@"简体中文"];
    for(int i=0;i<3;i++)[self item:a title:[NSString stringWithFormat:@"%@%@",i==_lang?@"✓ ":@"",langs[i]] then:^{
        self->_lang=i;[NSUserDefaults.standardUserDefaults setInteger:i forKey:@"air.language"];
        if(self->_started){air_language(self->_game,i);[self showFrame];}
    }];
    for(NSNumber *z in @[@100,@115,@130])[self item:a title:[NSString stringWithFormat:@"对话字号  %@%%",z] then:^{
        self->_zoom=z.integerValue;[NSUserDefaults.standardUserDefaults setInteger:self->_zoom forKey:@"gp_dialogue_size"];
        [self.view setNeedsLayout];
    }];
    [self display:a];
}
- (void)chapters {
    UIAlertController *a=[self alert:@"章节选择" note:@"测试入口会从所选场景的初始状态开始，不继承前面的选择。"];
    for(int k=0;k<air_chapters(_game);k++){
        int chapter=air_scene_name(_game,k);
        [self item:a title:[NSString stringWithFormat:@"SCENE  %03d",chapter] then:^{[self startScene:chapter];}];
    }
    [self display:a];
}
- (NSURL *)slot:(int)slot {return [_saves URLByAppendingPathComponent:[NSString stringWithFormat:@"air-%02d.sav",slot]];}
- (BOOL)store:(int)slot {
    if(!_started||_leaving)return NO;
    NSMutableData *d=[NSMutableData dataWithLength:air_save_size()];
    BOOL ok=air_save(_game,d.mutableBytes,d.length)&&[d writeToURL:[self slot:slot] options:NSDataWritingAtomic error:nil];
    _status.text=ok?(slot?@"存档已保存":@"进度已同步"):@"存档写入失败，请检查可用空间";
    return ok;
}
- (void)checkpoint { if(_started&&!_leaving)[self store:0]; }
- (void)load:(int)slot {
    NSData *d=[NSData dataWithContentsOfURL:[self slot:slot]];
    if(!d||!air_load(_game,d.bytes,d.length)){[self message:@"存档缺失、损坏或版本不一致，未修改当前进度。"];return;}
    [self stopSounds];[_history removeAllObjects];_started=YES;_lang=air_lang(_game);_lastBack=-1;_actors[0]=_actors[1]=-1;
    [self showFrame];
}
- (void)slots:(BOOL)write {
    [self stopAdvance];UIAlertController *a=[self alert:write?@"保存进度":@"读取进度" note:nil];
    for(int k=write?1:0;k<=8;k++){
        NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:[self slot:k].path error:nil];
        if(!attrs&&!write)continue;
        NSString *label=k?[NSString stringWithFormat:@"%02d",k]:@"自动";
        NSString *date=attrs?[NSDateFormatter localizedStringFromDate:attrs.fileModificationDate dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]:@"空档位";
        [self item:a title:[NSString stringWithFormat:@"%@    %@",label,date] then:^{
            if(!write){[self load:k];return;}
            if(!attrs){[self store:k];return;}
            UIAlertController *confirm=[self alert:@"覆盖这个档位？" note:date];
            [self item:confirm title:@"确认覆盖" then:^{ [self store:k]; }];[self display:confirm];
        }];
    }
    if(!a.actions.count)a.message=@"还没有保存的进度。";[self display:a];
}
- (void)menu {
    [self stopAdvance];UIAlertController *a=[self alert:@"游戏菜单" note:nil];
    if(_started){
        [self item:a title:@"自动阅读" then:^{[self action:HLE_QA_AUTO];}];[self item:a title:@"快进" then:^{[self action:HLE_QA_SKIP_TOGGLE];}];
        [self item:a title:@"存档" then:^{[self slots:YES];}];[self item:a title:@"读档" then:^{[self slots:NO];}];
        [self item:a title:@"保存当前进度并返回标题" then:^{if([self store:0])[self titleScreen];}];
    }
    [self item:a title:@"设置" then:^{[self settings];}];
    [self item:a title:@"返回启动器" then:^{[self action:HLE_QA_QUIT_GAME];}];[self display:a];
}
+ (BOOL)supports:(int)action {
    static const int enabled[]={0,GP_CAP_QA_AUTO,GP_CAP_QA_SKIP,GP_CAP_QA_CONFIRM,GP_CAP_QA_CONTEXT_MENU,
         GP_CAP_QA_SAVE,GP_CAP_QA_LOAD,GP_CAP_QA_RETURN_TITLE,GP_CAP_QA_QUIT_GAME,1,GP_CAP_QA_SETTINGS};
    return action>0&&action<=10&&enabled[action];
}
- (BOOL)action:(int)action {
    if(action==HLE_QA_SKIP_OFF){[self stopAdvance];return YES;}
    if(_leaving||_film||_busy||self.presentedViewController||![AirPlayer supports:action])return NO;
    if(!_started&&(action<=3||action==5||action==7))return NO;
    if(_started&&air_frame(_game)->kind==AIR_CHOICE&&action<=3)return NO;
    switch(action){
        case HLE_QA_AUTO:_automatic=!_automatic;_skipping=NO;[self schedule];break;
        case HLE_QA_SKIP_TOGGLE:_skipping=!_skipping;_automatic=NO;[self schedule];break;
        case HLE_QA_CONFIRM:if(_automatic||_skipping)[self stopAdvance];else [self advance:-1];break;
        case HLE_QA_CONTEXT_MENU:[self menu];break;
        case HLE_QA_SAVE:[self slots:YES];break;
        case HLE_QA_LOAD:[self slots:NO];break;
        case HLE_QA_SETTINGS:[self settings];break;
        case HLE_QA_RETURN_TITLE:if([self store:0])[self titleScreen];break;
        case HLE_QA_QUIT_GAME:
            if(_started&&![self store:0])return NO;
            _leaving=YES;[self stopAdvance];[self stopSounds];if(self.finished)self.finished();break;
        default:return NO;
    }
    if(self.refreshHUD)self.refreshHUD();return YES;
}
@end
