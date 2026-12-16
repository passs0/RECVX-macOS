#import <AppKit/AppKit.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include "macos_ui.h"
#include "settings.h"
#include "cheat.h"
#include "lang.h"

static _Atomic int g_ui_open = 0;
static void update_open_flag(void);

@interface RecvxRowBinder : NSObject
@property (nonatomic, assign) const Setting* setting;
@property (nonatomic, weak) NSTextField* valueLabel;
@property (nonatomic, weak) NSControl* control;
@end

@implementation RecvxRowBinder
- (void)switchChanged:(NSSwitch*)sender
{
    if (!_setting) return;
    settings_set(_setting, sender.state == NSControlStateValueOn ? 1 : 0);
}
- (void)popupChanged:(NSPopUpButton*)sender
{
    if (!_setting) return;
    settings_set(_setting, _setting->lo + (int)sender.indexOfSelectedItem);
}
- (void)sliderChanged:(NSSlider*)sender
{
    if (!_setting) return;
    int step = _setting->step > 0 ? _setting->step : 1;
    int v = _setting->lo + (int)lround((sender.doubleValue - _setting->lo) / step) * step;
    settings_set(_setting, v);
    if (_valueLabel) {
        char buf[64];
        _valueLabel.stringValue = [NSString stringWithUTF8String:settings_value(_setting, buf, sizeof buf)];
    }
}
- (void)actionClicked:(NSButton*)sender
{
    (void)sender;
    if (_setting) settings_act(_setting);
}
@end

@interface RecvxSettingsController : NSWindowController <NSWindowDelegate>
@property (nonatomic, strong) NSTabView* tabView;
@property (nonatomic, strong) NSMutableArray<RecvxRowBinder*>* binders;
@property (nonatomic, strong) NSTimer* refreshTimer;
@end

@implementation RecvxSettingsController

- (instancetype)init
{
    NSRect rect = NSMakeRect(0, 0, 700, 560);
    NSWindow* win = [[NSWindow alloc]
        initWithContentRect:rect
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    win.title = @"RECVX Settings";
    win.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    win.titlebarAppearsTransparent = YES;
    win.releasedWhenClosed = NO;
    win.minSize = NSMakeSize(560, 420);
    [win center];

    self = [super initWithWindow:win];
    if (self) {
        win.delegate = self;
        _binders = [NSMutableArray array];
        [self buildUI];
    }
    return self;
}

- (void)buildUI
{
    NSVisualEffectView* vfx = [[NSVisualEffectView alloc] initWithFrame:self.window.contentView.bounds];
    vfx.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    vfx.material = NSVisualEffectMaterialSidebar;
    vfx.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    vfx.state = NSVisualEffectStateActive;
    self.window.contentView = vfx;

    _tabView = [[NSTabView alloc] initWithFrame:NSZeroRect];
    _tabView.translatesAutoresizingMaskIntoConstraints = NO;
    _tabView.tabViewType = NSTopTabsBezelBorder;
    [vfx addSubview:_tabView];

    [NSLayoutConstraint activateConstraints:@[
        [_tabView.topAnchor constraintEqualToAnchor:vfx.topAnchor constant:38],
        [_tabView.leadingAnchor constraintEqualToAnchor:vfx.leadingAnchor constant:16],
        [_tabView.trailingAnchor constraintEqualToAnchor:vfx.trailingAnchor constant:-16],
        [_tabView.bottomAnchor constraintEqualToAnchor:vfx.bottomAnchor constant:-16],
    ]];

    [self rebuildTabs];
}

- (void)rebuildTabs
{
    while (_tabView.tabViewItems.count > 0) {
        [_tabView removeTabViewItem:_tabView.tabViewItems.lastObject];
    }
    [_binders removeAllObjects];

    for (int p = 0; p < SP_COUNT; p++) {
        if (p == SP_COOP || p == SP_ACHIEVEMENTS || p == SP_EXTRAS) continue;
        if (!settings_page_shown(p)) continue;

        NSTabViewItem* item = [[NSTabViewItem alloc] initWithIdentifier:@(p)];
        NSString* rawTitle = [NSString stringWithUTF8String:settings_pages[p]];
        item.label = [rawTitle capitalizedString];

        NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 640, 460)];
        scroll.hasVerticalScroller = YES;
        scroll.drawsBackground = NO;
        scroll.borderType = NSNoBorder;

        NSStackView* stack = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, 620, 460)];
        stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        stack.alignment = NSLayoutAttributeLeading;
        stack.spacing = 10;
        stack.edgeInsets = NSEdgeInsetsMake(14, 16, 16, 16);
        stack.translatesAutoresizingMaskIntoConstraints = NO;

        NSView* clipDoc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 620, 460)];
        clipDoc.translatesAutoresizingMaskIntoConstraints = NO;
        [clipDoc addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:clipDoc.topAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:clipDoc.leadingAnchor],
            [stack.trailingAnchor constraintEqualToAnchor:clipDoc.trailingAnchor],
            [stack.bottomAnchor constraintLessThanOrEqualToAnchor:clipDoc.bottomAnchor],
        ]];

        scroll.documentView = clipDoc;
        [NSLayoutConstraint activateConstraints:@[
            [clipDoc.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
        ]];

        for (int i = 0; i < g_settings_n; i++) {
            const Setting* s = &g_settings[i];
            if (s->page != p) continue;
            if (s->shown && !s->shown()) continue;

            if (s->group) {
                NSTextField* hdr = [NSTextField labelWithString:[NSString stringWithUTF8String:s->group]];
                hdr.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
                hdr.textColor = [NSColor secondaryLabelColor];
                [stack addArrangedSubview:hdr];
                [stack setCustomSpacing:4 afterView:hdr];
            }

            NSView* row = [self makeRowForSetting:s];
            [stack addArrangedSubview:row];
            [row.widthAnchor constraintEqualToAnchor:stack.widthAnchor constant:-32].active = YES;
        }

        item.view = scroll;
        [_tabView addTabViewItem:item];
    }
}

- (NSView*)makeRowForSetting:(const Setting*)s
{
    NSView* box = [[NSView alloc] initWithFrame:NSZeroRect];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    if (s->help) box.toolTip = [NSString stringWithUTF8String:s->help];

    NSTextField* title = [NSTextField labelWithString:[NSString stringWithUTF8String:s->label]];
    title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightRegular];
    title.textColor = [NSColor labelColor];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:title];

    RecvxRowBinder* binder = [[RecvxRowBinder alloc] init];
    binder.setting = s;
    [_binders addObject:binder];

    const char* locked = settings_locked(s);
    int cur = settings_get(s);
    int hi = settings_hi(s);

    NSControl* ctrl = nil;
    NSTextField* valLbl = nil;

    if (s->flags & SET_ACTION) {
        NSButton* btn = [NSButton buttonWithTitle:[NSString stringWithUTF8String:s->label]
                                           target:binder action:@selector(actionClicked:)];
        btn.bezelStyle = NSBezelStyleRounded;
        ctrl = btn;
    } else if (settings_is_bool(s)) {
        NSSwitch* sw = [[NSSwitch alloc] initWithFrame:NSZeroRect];
        sw.state = cur ? NSControlStateValueOn : NSControlStateValueOff;
        sw.target = binder;
        sw.action = @selector(switchChanged:);
        ctrl = sw;
    } else if (s->names || s->name || (hi - s->lo) <= 12) {
        NSPopUpButton* pop = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        pop.controlSize = NSControlSizeRegular;
        for (int v = s->lo; v <= hi; v += (s->step > 0 ? s->step : 1)) {
            char buf[64];
            const char* txt = settings_value_of(s, v, buf, sizeof buf);
            [pop addItemWithTitle:[NSString stringWithUTF8String:txt]];
        }
        int idx = (cur - s->lo) / (s->step > 0 ? s->step : 1);
        if (idx >= 0 && idx < (int)pop.numberOfItems) [pop selectItemAtIndex:idx];
        pop.target = binder;
        pop.action = @selector(popupChanged:);
        ctrl = pop;
    } else {
        NSSlider* sl = [NSSlider sliderWithValue:cur minValue:s->lo maxValue:hi
                                           target:binder action:@selector(sliderChanged:)];
        sl.continuous = YES;
        ctrl = sl;
        char buf[64];
        valLbl = [NSTextField labelWithString:[NSString stringWithUTF8String:settings_value(s, buf, sizeof buf)]];
        valLbl.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
        valLbl.textColor = [NSColor secondaryLabelColor];
        valLbl.alignment = NSTextAlignmentRight;
        valLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [box addSubview:valLbl];
        binder.valueLabel = valLbl;
    }

    ctrl.translatesAutoresizingMaskIntoConstraints = NO;
    ctrl.enabled = (locked == NULL);
    binder.control = ctrl;
    [box addSubview:ctrl];

    [NSLayoutConstraint activateConstraints:@[
        [box.heightAnchor constraintGreaterThanOrEqualToConstant:28],
        [title.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [title.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [ctrl.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [ctrl.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    ]];

    if (valLbl) {
        [NSLayoutConstraint activateConstraints:@[
            [ctrl.widthAnchor constraintEqualToConstant:170],
            [valLbl.trailingAnchor constraintEqualToAnchor:ctrl.leadingAnchor constant:-10],
            [valLbl.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
            [valLbl.widthAnchor constraintGreaterThanOrEqualToConstant:54],
        ]];
    } else if ([ctrl isKindOfClass:[NSPopUpButton class]]) {
        [ctrl.widthAnchor constraintGreaterThanOrEqualToConstant:170].active = YES;
    }

    return box;
}

- (void)refreshValues
{
    for (RecvxRowBinder* b in _binders) {
        const Setting* s = b.setting;
        if (!s || !b.control) continue;
        b.control.enabled = (settings_locked(s) == NULL);
        int cur = settings_get(s);
        if ([b.control isKindOfClass:[NSSwitch class]]) {
            ((NSSwitch*)b.control).state = cur ? NSControlStateValueOn : NSControlStateValueOff;
        } else if ([b.control isKindOfClass:[NSPopUpButton class]]) {
            int idx = (cur - s->lo) / (s->step > 0 ? s->step : 1);
            NSPopUpButton* pop = (NSPopUpButton*)b.control;
            if (idx >= 0 && idx < (int)pop.numberOfItems) [pop selectItemAtIndex:idx];
        } else if ([b.control isKindOfClass:[NSSlider class]]) {
            ((NSSlider*)b.control).doubleValue = cur;
            if (b.valueLabel) {
                char buf[64];
                b.valueLabel.stringValue = [NSString stringWithUTF8String:settings_value(s, buf, sizeof buf)];
            }
        }
    }
}

- (void)showWindow:(id)sender
{
    [self refreshValues];
    [super showWindow:sender];
    [self.window makeKeyAndOrderFront:nil];
    if (!_refreshTimer) {
        _refreshTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(refreshValues) userInfo:nil repeats:YES];
    }
}

- (void)windowWillClose:(NSNotification*)notification
{
    (void)notification;
    [_refreshTimer invalidate];
    _refreshTimer = nil;
    settings_save_later();
    dispatch_async(dispatch_get_main_queue(), ^{ update_open_flag(); });
}
@end

@interface RecvxCheatsController : NSWindowController <NSWindowDelegate>
@property (nonatomic, strong) NSTextField* statusLabel;
@property (nonatomic, strong) NSSwitch* infHealthSwitch;
@property (nonatomic, strong) NSSwitch* infAmmoSwitch;
@property (nonatomic, strong) NSSwitch* unlockSwitch;
@property (nonatomic, strong) NSPopUpButton* noclipPopup;
@property (nonatomic, strong) NSPopUpButton* itemPopup;
@property (nonatomic, strong) NSTextField* itemCountField;
@property (nonatomic, strong) NSPopUpButton* stagePopup;
@property (nonatomic, strong) NSPopUpButton* roomPopup;
@property (nonatomic, strong) NSPopUpButton* entryPopup;
@property (nonatomic, strong) NSPopUpButton* enemyPopup;
@property (nonatomic, strong) NSMutableArray<NSNumber*>* roomIndices;
@property (nonatomic, strong) NSTimer* pollTimer;
@end

@implementation RecvxCheatsController

- (instancetype)init
{
    NSRect rect = NSMakeRect(0, 0, 500, 520);
    NSWindow* win = [[NSWindow alloc]
        initWithContentRect:rect
                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                             NSWindowStyleMaskFullSizeContentView)
                    backing:NSBackingStoreBuffered
                      defer:NO];
    win.title = @"RECVX Cheats";
    win.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    win.titlebarAppearsTransparent = YES;
    win.releasedWhenClosed = NO;
    [win center];

    self = [super initWithWindow:win];
    if (self) {
        win.delegate = self;
        _roomIndices = [NSMutableArray array];
        [self buildUI];
    }
    return self;
}

- (void)buildUI
{
    NSVisualEffectView* vfx = [[NSVisualEffectView alloc] initWithFrame:self.window.contentView.bounds];
    vfx.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    vfx.material = NSVisualEffectMaterialSidebar;
    vfx.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    vfx.state = NSVisualEffectStateActive;
    self.window.contentView = vfx;

    NSStackView* stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 12;
    stack.edgeInsets = NSEdgeInsetsMake(44, 20, 20, 20);
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [vfx addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:vfx.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:vfx.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:vfx.trailingAnchor],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:vfx.bottomAnchor],
    ]];

    _statusLabel = [NSTextField labelWithString:@"Claire  HP 0   Stage 0  Room 0  Pos 0"];
    _statusLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium];
    _statusLabel.textColor = [NSColor secondaryLabelColor];
    [stack addArrangedSubview:_statusLabel];

    _infHealthSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    _infHealthSwitch.target = self; _infHealthSwitch.action = @selector(toggleHealth:);
    _infAmmoSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    _infAmmoSwitch.target = self; _infAmmoSwitch.action = @selector(toggleAmmo:);
    _unlockSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    _unlockSwitch.target = self; _unlockSwitch.action = @selector(toggleUnlock:);

    [stack addArrangedSubview:[self rowWithTitle:@"Infinite Health" control:_infHealthSwitch]];
    [stack addArrangedSubview:[self rowWithTitle:@"Infinite Ammo" control:_infAmmoSwitch]];
    [stack addArrangedSubview:[self rowWithTitle:@"Unlock With No Key" control:_unlockSwitch]];

    _noclipPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_noclipPopup addItemsWithTitles:@[@"Off", @"Walls", @"Walls and Flight"]];
    _noclipPopup.target = self; _noclipPopup.action = @selector(noclipChanged:);
    [stack addArrangedSubview:[self rowWithTitle:@"Pass Through Walls" control:_noclipPopup]];

    NSStackView* actions = [[NSStackView alloc] init];
    actions.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    actions.spacing = 8;
    NSButton* healBtn = [NSButton buttonWithTitle:@"Heal Now" target:self action:@selector(healNow:)];
    NSButton* saveBtn = [NSButton buttonWithTitle:@"Save Now" target:self action:@selector(saveNow:)];
    NSButton* boxBtn = [NSButton buttonWithTitle:@"Item Box" target:self action:@selector(openBox:)];
    NSButton* loadBtn = [NSButton buttonWithTitle:@"Load Game" target:self action:@selector(loadGame:)];
    [actions addArrangedSubview:healBtn];
    [actions addArrangedSubview:saveBtn];
    [actions addArrangedSubview:boxBtn];
    [actions addArrangedSubview:loadBtn];
    [stack addArrangedSubview:actions];

    NSTextField* itemHdr = [NSTextField labelWithString:@"ADD ITEM"];
    itemHdr.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    itemHdr.textColor = [NSColor secondaryLabelColor];
    [stack addArrangedSubview:itemHdr];

    NSStackView* itemRow = [[NSStackView alloc] init];
    itemRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    itemRow.spacing = 8;
    _itemPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_itemPopup.widthAnchor constraintEqualToConstant:260].active = YES;
    _itemCountField = [NSTextField textFieldWithString:@"1"];
    [_itemCountField.widthAnchor constraintEqualToConstant:52].active = YES;
    NSButton* giveBtn = [NSButton buttonWithTitle:@"Add" target:self action:@selector(addItem:)];
    [itemRow addArrangedSubview:_itemPopup];
    [itemRow addArrangedSubview:_itemCountField];
    [itemRow addArrangedSubview:giveBtn];
    [stack addArrangedSubview:itemRow];

    NSTextField* tpHdr = [NSTextField labelWithString:@"TELEPORT"];
    tpHdr.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    tpHdr.textColor = [NSColor secondaryLabelColor];
    [stack addArrangedSubview:tpHdr];

    _stagePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    _stagePopup.target = self; _stagePopup.action = @selector(stageChanged:);
    _roomPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    _roomPopup.target = self; _roomPopup.action = @selector(roomChanged:);
    _entryPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    _entryPopup.target = self; _entryPopup.action = @selector(entryChanged:);
    [stack addArrangedSubview:[self rowWithTitle:@"Location" control:_stagePopup]];
    [stack addArrangedSubview:[self rowWithTitle:@"Room" control:_roomPopup]];
    [stack addArrangedSubview:[self rowWithTitle:@"Entry" control:_entryPopup]];
    NSButton* tpBtn = [NSButton buttonWithTitle:@"Teleport" target:self action:@selector(doTeleport:)];
    [stack addArrangedSubview:tpBtn];

    NSTextField* enemyHdr = [NSTextField labelWithString:@"SPAWN ENEMY"];
    enemyHdr.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    enemyHdr.textColor = [NSColor secondaryLabelColor];
    [stack addArrangedSubview:enemyHdr];

    NSStackView* enemyRow = [[NSStackView alloc] init];
    enemyRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    enemyRow.spacing = 8;
    _enemyPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_enemyPopup.widthAnchor constraintEqualToConstant:300].active = YES;
    int sc = spawn_count();
    for (int i = 0; i < sc; i++) {
        [_enemyPopup addItemWithTitle:[NSString stringWithUTF8String:spawn_name(i)]];
    }
    NSButton* spawnBtn = [NSButton buttonWithTitle:@"Spawn" target:self action:@selector(spawnEnemy:)];
    [enemyRow addArrangedSubview:_enemyPopup];
    [enemyRow addArrangedSubview:spawnBtn];
    [stack addArrangedSubview:enemyRow];

    [self populateItems];
    [self populateStages];
}

- (NSView*)rowWithTitle:(NSString*)text control:(NSControl*)ctrl
{
    NSView* v = [[NSView alloc] initWithFrame:NSZeroRect];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    NSTextField* lbl = [NSTextField labelWithString:text];
    lbl.font = [NSFont systemFontOfSize:13 weight:NSFontWeightRegular];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    ctrl.translatesAutoresizingMaskIntoConstraints = NO;
    [v addSubview:lbl];
    [v addSubview:ctrl];
    [NSLayoutConstraint activateConstraints:@[
        [v.widthAnchor constraintEqualToConstant:460],
        [v.heightAnchor constraintGreaterThanOrEqualToConstant:26],
        [lbl.leadingAnchor constraintEqualToAnchor:v.leadingAnchor],
        [lbl.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
        [ctrl.trailingAnchor constraintEqualToAnchor:v.trailingAnchor],
        [ctrl.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],
    ]];
    if ([ctrl isKindOfClass:[NSPopUpButton class]]) {
        [ctrl.widthAnchor constraintEqualToConstant:260].active = YES;
    }
    return v;
}

- (void)populateItems
{
    [_itemPopup removeAllItems];
    for (int i = 1; i < CHEAT_ITEMS; i++) {
        const char* nm = g_cheat.names[i][0] ? g_cheat.names[i] : NULL;
        NSString* title = nm ? [NSString stringWithFormat:@"%d: %s", i, nm]
                             : [NSString stringWithFormat:@"Item #%d", i];
        [_itemPopup addItemWithTitle:title];
        _itemPopup.lastItem.tag = i;
    }
    if (g_cheat.give_id > 0) [_itemPopup selectItemWithTag:g_cheat.give_id];
}

- (void)populateStages
{
    [_stagePopup removeAllItems];
    int k = 0;
    for (int s = 0; s < 10; s++) {
        tp_stage_first(s, &k);
        if (k > 0) {
            [_stagePopup addItemWithTitle:[NSString stringWithUTF8String:tp_stage_name(s)]];
            _stagePopup.lastItem.tag = s;
        }
    }
    if (_stagePopup.numberOfItems > 0) {
        [_stagePopup selectItemWithTag:g_cheat.tp_stg];
        if (!_stagePopup.selectedItem) [_stagePopup selectItemAtIndex:0];
        [self populateRoomsForStage:(int)_stagePopup.selectedTag];
    }
}

- (void)populateRoomsForStage:(int)stg
{
    [_roomPopup removeAllItems];
    [_roomIndices removeAllObjects];
    int n = tp_count();
    for (int i = 0; i < n; i++) {
        const TpRoom* r = tp_room(i);
        if (r->stg != stg) continue;
        char buf[128];
        tp_room_name(i, 1, buf, sizeof buf);
        [_roomPopup addItemWithTitle:[NSString stringWithUTF8String:buf]];
        [_roomIndices addObject:@(i)];
    }
    if (_roomIndices.count > 0) {
        [self populateEntriesForRoom:_roomIndices[0].intValue];
    }
}

- (void)populateEntriesForRoom:(int)roomIdx
{
    [_entryPopup removeAllItems];
    int m = tp_entries(roomIdx);
    for (int p = 0; p < m; p++) {
        char buf[160];
        tp_entry_name(roomIdx, p, buf, sizeof buf);
        [_entryPopup addItemWithTitle:[NSString stringWithUTF8String:buf]];
    }
}

- (void)pollState
{
    CheatState* c = &g_cheat;
    _statusLabel.stringValue = [NSString stringWithFormat:@"%s  HP %d   Stage %d  Room %d  Pos %d",
                                c->player ? "Chris" : "Claire", c->hp, c->stg, c->rom, c->pos];
    _infHealthSwitch.state = c->inf_health ? NSControlStateValueOn : NSControlStateValueOff;
    _infAmmoSwitch.state = c->inf_ammo ? NSControlStateValueOn : NSControlStateValueOff;
    _unlockSwitch.state = c->unlock ? NSControlStateValueOn : NSControlStateValueOff;
    if (c->noclip >= 0 && c->noclip < 3) [_noclipPopup selectItemAtIndex:c->noclip];
    if (_stagePopup.numberOfItems == 0 && tp_count() > 0) [self populateStages];
    if (_itemPopup.numberOfItems > 0 && g_cheat.names[1][0] && [[_itemPopup itemAtIndex:0].title hasPrefix:@"Item #"]) {
        [self populateItems];
    }
}

- (void)toggleHealth:(NSSwitch*)s { g_cheat.inf_health = (s.state == NSControlStateValueOn); }
- (void)toggleAmmo:(NSSwitch*)s { g_cheat.inf_ammo = (s.state == NSControlStateValueOn); }
- (void)toggleUnlock:(NSSwitch*)s { g_cheat.unlock = (s.state == NSControlStateValueOn); }
- (void)noclipChanged:(NSPopUpButton*)p { g_cheat.noclip = (int)p.indexOfSelectedItem; }
- (void)healNow:(id)s { (void)s; __atomic_or_fetch(&g_cheat.request, CHEAT_HEAL, __ATOMIC_ACQ_REL); }
- (void)saveNow:(id)s { (void)s; __atomic_or_fetch(&g_cheat.request, CHEAT_SAVE, __ATOMIC_ACQ_REL); }
- (void)openBox:(id)s { (void)s; __atomic_or_fetch(&g_cheat.request, CHEAT_BOX, __ATOMIC_ACQ_REL); }
- (void)loadGame:(id)s { (void)s; __atomic_or_fetch(&g_cheat.request, CHEAT_LOAD, __ATOMIC_ACQ_REL); }
- (void)addItem:(id)s
{
    (void)s;
    g_cheat.give_id = (int)_itemPopup.selectedTag;
    int cnt = _itemCountField.intValue;
    g_cheat.give_count = cnt > 0 ? cnt : 1;
    __atomic_or_fetch(&g_cheat.request, CHEAT_GIVE, __ATOMIC_ACQ_REL);
}
- (void)stageChanged:(NSPopUpButton*)p
{
    g_cheat.tp_stg = (int)p.selectedTag;
    [self populateRoomsForStage:g_cheat.tp_stg];
    if (_roomIndices.count > 0) {
        const TpRoom* r = tp_room(_roomIndices[0].intValue);
        g_cheat.tp_rom = r->rom;
        g_cheat.tp_pos = 0;
    }
}
- (void)roomChanged:(NSPopUpButton*)p
{
    NSInteger idx = p.indexOfSelectedItem;
    if (idx >= 0 && idx < (NSInteger)_roomIndices.count) {
        int ri = _roomIndices[(NSUInteger)idx].intValue;
        const TpRoom* r = tp_room(ri);
        g_cheat.tp_stg = r->stg;
        g_cheat.tp_rom = r->rom;
        g_cheat.tp_pos = 0;
        [self populateEntriesForRoom:ri];
    }
}
- (void)entryChanged:(NSPopUpButton*)p { g_cheat.tp_pos = (int)p.indexOfSelectedItem; }
- (void)doTeleport:(id)s { (void)s; __atomic_or_fetch(&g_cheat.request, CHEAT_TELEPORT, __ATOMIC_ACQ_REL); }
- (void)spawnEnemy:(id)s
{
    (void)s;
    g_cheat.spawn_idx = (int)_enemyPopup.indexOfSelectedItem;
    __atomic_or_fetch(&g_cheat.request, CHEAT_SPAWN, __ATOMIC_ACQ_REL);
}

- (void)showWindow:(id)sender
{
    [self pollState];
    [super showWindow:sender];
    [self.window makeKeyAndOrderFront:nil];
    if (!_pollTimer) {
        _pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(pollState) userInfo:nil repeats:YES];
    }
}

- (void)windowWillClose:(NSNotification*)notification
{
    (void)notification;
    [_pollTimer invalidate];
    _pollTimer = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ update_open_flag(); });
}
@end

static RecvxSettingsController* g_settings_wc;
static RecvxCheatsController* g_cheats_wc;

static void update_open_flag(void)
{
    int open = ((g_settings_wc && g_settings_wc.window.visible) ||
                (g_cheats_wc && g_cheats_wc.window.visible)) ? 1 : 0;
    atomic_store_explicit(&g_ui_open, open, memory_order_release);
}

void macos_ui_show_settings(int show)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (show) {
            if (!g_settings_wc) g_settings_wc = [[RecvxSettingsController alloc] init];
            [g_settings_wc showWindow:nil];
        } else if (g_settings_wc) {
            [g_settings_wc close];
        }
        update_open_flag();
    });
}

void macos_ui_toggle_settings(void)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL isVis = g_settings_wc && g_settings_wc.window.visible;
        if (!isVis) {
            if (!g_settings_wc) g_settings_wc = [[RecvxSettingsController alloc] init];
            [g_settings_wc showWindow:nil];
        } else {
            [g_settings_wc close];
        }
        update_open_flag();
    });
}

void macos_ui_show_cheats(int show)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (show) {
            if (!g_cheats_wc) g_cheats_wc = [[RecvxCheatsController alloc] init];
            [g_cheats_wc showWindow:nil];
        } else if (g_cheats_wc) {
            [g_cheats_wc close];
        }
        update_open_flag();
    });
}

void macos_ui_toggle_cheats(void)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL isVis = g_cheats_wc && g_cheats_wc.window.visible;
        if (!isVis) {
            if (!g_cheats_wc) g_cheats_wc = [[RecvxCheatsController alloc] init];
            [g_cheats_wc showWindow:nil];
        } else {
            [g_cheats_wc close];
        }
        update_open_flag();
    });
}

void macos_ui_close_all(void)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_settings_wc) [g_settings_wc close];
        if (g_cheats_wc) [g_cheats_wc close];
        update_open_flag();
    });
}

int macos_ui_is_open(void)
{
    return atomic_load_explicit(&g_ui_open, memory_order_acquire);
}
