/*
 * WhoIsCallingCC 1.0.1
 *
 * Architecture = stable Button module (Daikin path).
 *
 * Tap  → toggle WhoIsCallingEnabled
 * Long → cancel CC expand + open Settings → WhoozItPro → Search Cache
 *        (prefs:root=WhoozItPro&path=Search%20Cache).
 *
 *        The path= lookup resolves specifiers by -[PSSpecifier identifier],
 *        which is id ?: label ?: key.  Stock WhoozItPro labels both the
 *        Search Cache group header and the link cell below it "Search Cache",
 *        so the lookup hit the header first — no detail controller, no push.
 *        layout/DEBIAN/postinst gives that header an id of its own, which
 *        frees the name for the link cell; the URL here needs nothing special.
 *
 * Open path follows SSHonCC:
 *   [[SpringBoard sharedApplication] pluginUserAgent]
 *     openURL:allowUnlock:animated:
 * (Avoid SBSOpenSensitiveURLAndUnlock from CC — can hang SpringBoard ~6s.)
 */

#import <UIKit/UIKit.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <QuartzCore/QuartzCore.h>

#pragma mark - ControlCenterUIKit (runtime, no link — same as Daikin 1.0.2)

@interface CCUIContentModuleContentViewController : UIViewController
@end

@interface CCUIButtonModuleViewController : CCUIContentModuleContentViewController
@property (nonatomic, retain) UIImage *glyphImage;
@property (nonatomic, assign, getter=isSelected) BOOL selected;
- (void)refreshState;
- (void)setSelectedGlyphColor:(UIColor *)color;
- (void)buttonTapped:(id)button forEvent:(id)event;
- (void)buttonLongPressed:(id)button forEvent:(id)event;
- (void)willTransitionToExpandedContentMode:(BOOL)expanded;
- (void)didTransitionToExpandedContentMode:(BOOL)expanded;
- (CGFloat)preferredExpandedContentHeight;
- (BOOL)shouldBeginTransitionToExpandedContentModule;
@end

@protocol CCUIContentModule <NSObject>
- (UIViewController *)contentViewController;
@end

#pragma mark - WhoIsCalling prefs

static NSString * const kWICSettingsChanged = @"com.iarrays.WhoIsCallingSettingsChangedNotification";

static BOOL WICReadEnabled(void) {
	Boolean exists = false;
	Boolean val = CFPreferencesGetAppBooleanValue(CFSTR("WhoIsCallingEnabled"),
	                                              CFSTR("com.iarrays.whoiscalling"),
	                                              &exists);
	if (!exists)
		return YES;
	return val ? YES : NO;
}

static void WICWriteEnabled(BOOL on) {
	CFPreferencesSetAppValue(CFSTR("WhoIsCallingEnabled"),
	                         on ? kCFBooleanTrue : kCFBooleanFalse,
	                         CFSTR("com.iarrays.whoiscalling"));
	CFPreferencesAppSynchronize(CFSTR("com.iarrays.whoiscalling"));
	CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
	                                     (__bridge CFStringRef)kWICSettingsChanged,
	                                     NULL, NULL, true);
}

static void WICHapticLight(void) {
	if (@available(iOS 10.0, *)) {
		UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
		[g impactOccurred];
	} else {
		AudioServicesPlaySystemSound(1519);
	}
}

// SSHonCC-style open: SBUserAgent -openURL:allowUnlock:animated:
// (SBSOpenSensitiveURLAndUnlock blocked SpringBoard ~6s from CC.)
static id WICUserAgent(void) {
	UIApplication *app = [UIApplication sharedApplication];
	if ([app respondsToSelector:@selector(pluginUserAgent)])
		return ((id (*)(id, SEL))objc_msgSend)(app, @selector(pluginUserAgent));

	Class uaCls = NSClassFromString(@"SBUserAgent");
	if ([uaCls respondsToSelector:@selector(sharedUserAgent)])
		return ((id (*)(id, SEL))objc_msgSend)(uaCls, @selector(sharedUserAgent));
	return nil;
}

static void WICOpenSearchCacheSettings(void) {
	// PreferenceLoader entry label = WhoozItPro; nested cell = Search Cache
	NSURL *url = [NSURL URLWithString:@"prefs:root=WhoozItPro&path=Search%20Cache"];
	if (!url)
		url = [NSURL URLWithString:@"prefs:root=WhoozItPro"];
	if (!url)
		return;

	id agent = WICUserAgent();
	if (agent && [agent respondsToSelector:@selector(openURL:allowUnlock:animated:)]) {
		// SSHonCC: allowUnlock:YES animated:NO
		((void (*)(id, SEL, id, BOOL, BOOL))objc_msgSend)(
			agent, @selector(openURL:allowUnlock:animated:), url, YES, NO);
		return;
	}

	// Fallback: LSApplicationWorkspace (async-ish, no SBS hang path)
	Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
	id workspace = [wsCls respondsToSelector:@selector(defaultWorkspace)]
	                   ? ((id (*)(id, SEL))objc_msgSend)(wsCls, @selector(defaultWorkspace))
	                   : nil;
	if (workspace && [workspace respondsToSelector:@selector(openSensitiveURL:withOptions:)]) {
		((void (*)(id, SEL, id, id))objc_msgSend)(workspace, @selector(openSensitiveURL:withOptions:), url, nil);
		return;
	}

	UIApplication *app = [UIApplication sharedApplication];
	if ([app respondsToSelector:@selector(openURL:options:completionHandler:)]) {
		[app openURL:url options:@{} completionHandler:nil];
	}
}

#pragma mark - Button VC

static void WICSettingsNotify(CFNotificationCenterRef center, void *observer,
                              CFStringRef name, const void *object, CFDictionaryRef userInfo);

@interface WhoIsCallingCCButtonVC : CCUIButtonModuleViewController
@property (nonatomic, strong) UIImage *glyphOff;
@property (nonatomic, strong) UIImage *glyphOn;
@property (nonatomic, assign) BOOL suppressTapFromLongPress;
@property (nonatomic, assign) BOOL settingsOpenScheduled;
@property (nonatomic, assign) CFTimeInterval lastLongPressAt;
@property (nonatomic, strong) UILongPressGestureRecognizer *wicLongPress;
- (void)wic_reloadFromPrefs;
- (UIImage *)wic_imageNamed:(NSString *)name original:(BOOL)original;
- (void)wic_applyVisualForEnabled:(BOOL)on;
- (void)wic_armLongPressOpen;
- (void)wic_performOpenSettingsIfNeeded;
- (void)wic_handleLongPress:(UILongPressGestureRecognizer *)gr;
@end

@implementation WhoIsCallingCCButtonVC

- (UIImage *)wic_imageNamed:(NSString *)name original:(BOOL)original {
	NSBundle *b = [NSBundle bundleForClass:self.class];
	UIImage *img = [UIImage imageNamed:name inBundle:b compatibleWithTraitCollection:nil];
	if (!img)
		img = [UIImage imageNamed:name inBundle:b withConfiguration:nil];
	if (!img)
		return nil;
	return [img imageWithRenderingMode:original ? UIImageRenderingModeAlwaysOriginal
	                                          : UIImageRenderingModeAlwaysTemplate];
}

- (instancetype)init {
	if ((self = [super init])) {
		self.glyphOff = [self wic_imageNamed:@"IconWhite" original:YES];
		self.glyphOn  = [self wic_imageNamed:@"IconOn" original:YES];
		if (!self.glyphOff)
			self.glyphOff = [self wic_imageNamed:@"Icon" original:NO];
		if (!self.glyphOn)
			self.glyphOn = self.glyphOff;

		if ([self respondsToSelector:@selector(setSelectedGlyphColor:)])
			[self setSelectedGlyphColor:[UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0]];

		[self wic_reloadFromPrefs];

		CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
		                                (__bridge const void *)self,
		                                WICSettingsNotify,
		                                (__bridge CFStringRef)kWICSettingsChanged,
		                                NULL,
		                                CFNotificationSuspensionBehaviorDeliverImmediately);
	}
	return self;
}

- (void)dealloc {
	CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
	                                        (__bridge const void *)self);
}

- (void)viewDidLoad {
	[super viewDidLoad];
	// SSHonCC pattern: own long-press recognizer (in addition to expand cancel).
	if (!self.wicLongPress) {
		self.wicLongPress = [[UILongPressGestureRecognizer alloc] initWithTarget:self
		                                                                  action:@selector(wic_handleLongPress:)];
		self.wicLongPress.minimumPressDuration = 0.45;
		self.wicLongPress.cancelsTouchesInView = NO;
		[self.view addGestureRecognizer:self.wicLongPress];
	}
}

- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self wic_reloadFromPrefs];
}

- (void)wic_applyVisualForEnabled:(BOOL)on {
	self.glyphImage = on ? self.glyphOn : self.glyphOff;
	// Use super setSelected so we don't recurse through our override incorrectly
	// when applying intentional state — override still clamps foreign sets.
	[super setSelected:on];
	if ([self respondsToSelector:@selector(refreshState)])
		[self refreshState];
}

- (void)wic_reloadFromPrefs {
	[self wic_applyVisualForEnabled:WICReadEnabled()];
}

// Block CC from flipping selected independently of enabled prefs.
- (void)setSelected:(BOOL)selected {
	BOOL on = WICReadEnabled();
	[super setSelected:on];
	self.glyphImage = on ? self.glyphOn : self.glyphOff;
}

- (void)buttonTapped:(id)button forEvent:(id)event {
	if (self.suppressTapFromLongPress) {
		self.suppressTapFromLongPress = NO;
		// Finger-up after long-press: open now (safe point).
		[self wic_performOpenSettingsIfNeeded];
		[self wic_reloadFromPrefs];
		return;
	}

	BOOL next = !WICReadEnabled();
	WICWriteEnabled(next);
	[self wic_applyVisualForEnabled:next];
}

- (void)buttonLongPressed:(id)button forEvent:(id)event {
	[self wic_armLongPressOpen];
}

- (void)wic_handleLongPress:(UILongPressGestureRecognizer *)gr {
	if (gr.state != UIGestureRecognizerStateBegan)
		return;
	[self wic_armLongPressOpen];
}

// Cancel empty expand sheet. Arm open; actual open waits for finger-up / short delay.
- (BOOL)shouldBeginTransitionToExpandedContentModule {
	[self wic_armLongPressOpen];
	return NO;
}

- (void)willTransitionToExpandedContentMode:(BOOL)expanded {
	if (expanded)
		[self wic_armLongPressOpen];
	if ([CCUIButtonModuleViewController instancesRespondToSelector:@selector(willTransitionToExpandedContentMode:)])
		[super willTransitionToExpandedContentMode:expanded];
}

- (void)wic_armLongPressOpen {
	CFTimeInterval now = CACurrentMediaTime();
	if (self.suppressTapFromLongPress && (now - self.lastLongPressAt) < 1.0)
		return;
	self.lastLongPressAt = now;
	self.suppressTapFromLongPress = YES;
	self.settingsOpenScheduled = NO;

	WICHapticLight();

	// SBUserAgent open is non-blocking (unlike SBSOpenSensitiveURLAndUnlock).
	// Still prefer opening slightly after arm so expand-cancel finishes first.
	__weak typeof(self) weakSelf = self;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		__strong typeof(weakSelf) self = weakSelf;
		if (!self)
			return;
		[self wic_performOpenSettingsIfNeeded];
	});

	// Clear sticky suppress if no buttonTapped arrives.
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
	               dispatch_get_main_queue(), ^{
		__strong typeof(weakSelf) self = weakSelf;
		if (self)
			self.suppressTapFromLongPress = NO;
	});
}

- (void)wic_performOpenSettingsIfNeeded {
	if (self.settingsOpenScheduled)
		return;
	self.settingsOpenScheduled = YES;

	dispatch_async(dispatch_get_main_queue(), ^{
		WICOpenSearchCacheSettings();
	});
}

@end

static void WICSettingsNotify(CFNotificationCenterRef center, void *observer,
                              CFStringRef name, const void *object, CFDictionaryRef userInfo) {
	WhoIsCallingCCButtonVC *vc = (__bridge WhoIsCallingCCButtonVC *)observer;
	dispatch_async(dispatch_get_main_queue(), ^{
		[vc wic_reloadFromPrefs];
	});
}

#pragma mark - Principal class

@interface WhoIsCallingCC : NSObject <CCUIContentModule>
@property (nonatomic, strong) WhoIsCallingCCButtonVC *vc;
@end

@implementation WhoIsCallingCC
- (UIViewController *)contentViewController {
	if (!_vc)
		_vc = [[WhoIsCallingCCButtonVC alloc] init];
	return _vc;
}
@end
