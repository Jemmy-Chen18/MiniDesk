// MiniDesk: isolate the optional, version-specific Sidecar calls in a short-lived process.
// No private frameworks are linked into the UI. Never accept a target by substring.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <unistd.h>

@protocol Tablet <NSObject>
- (id)identifier;
- (NSString *)name;
- (NSString *)model;
@end
@protocol DisplayLink <NSObject>
+ (instancetype)sharedManager;
- (NSArray *)devices;
- (NSArray *)connectedDevices;
- (id)configForDevice:(id)device;
- (void)connectToDevice:(id)device completion:(void (^)(NSError *))handler;
- (void)disconnectFromDevice:(id)device completion:(void (^)(NSError *))handler;
@end
@protocol DisplayInfo <NSObject>
- (id)displayID;
@end

static void sendJSON(NSDictionary *object) __attribute__((noreturn));
static void sendJSON(NSDictionary *object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (data) fwrite(data.bytes, 1, data.length, stdout);
    fflush(stdout);
    _exit(data ? 0 : 1);
}
static void fail(NSString *message) __attribute__((noreturn));
static void fail(NSString *message) { sendJSON(@{@"error":message}); }

static BOOL match(Class c, SEL s, const char *encoding) {
    Method m = class_getInstanceMethod(c,s);
    return m && strcmp(method_getTypeEncoding(m),encoding)==0;
}

static NSString *keyFor(id<Tablet> d) {
    if (![d respondsToSelector:@selector(identifier)] || ![d respondsToSelector:@selector(model)]) return nil;
    NSString *model = d.model;
    if (![model isKindOfClass:NSString.class] || ![model hasPrefix:@"iPad"]) return nil;
    id key = d.identifier;
    if ([key isKindOfClass:NSUUID.class]) return [key UUIDString];
    return ([key isKindOfClass:NSString.class] && [key length]) ? key : nil;
}

static void execute(NSArray<NSString *> *args) {
    if (args.count < 2) fail(@"helper.ui");
    NSString *op = args[1];
    BOOL list = [op isEqual:@"list"], start = [op isEqual:@"connect"];
    if (!list && (args.count != 3 || (!start && ![op isEqual:@"disconnect"]))) fail(@"helper.target");
    alarm(list ? 6 : 32);
    NSString *fallback = @"helper.unsupported";
    if (!dlopen("/System/Library/PrivateFrameworks/SidecarCore.framework/SidecarCore",RTLD_NOW|RTLD_LOCAL)) fail(fallback);
    Class<DisplayLink> cls=(Class<DisplayLink>)NSClassFromString(@"SidecarDisplayManager");
    Class device=NSClassFromString(@"SidecarDevice");
    if (!cls || !device ||
        !match(object_getClass(cls), @selector(sharedManager), "@16@0:8") ||
        !match(cls, @selector(devices), "@16@0:8") ||
        !match(cls, @selector(connectedDevices), "@16@0:8") ||
        !match(device,@selector(identifier),"@16@0:8") ||
        !match(device,@selector(model),"@16@0:8") ||
        !match(device,@selector(name),"@16@0:8") ||
        !match(cls,@selector(connectToDevice:completion:),"v32@0:8@16@?24") ||
        !match(cls,@selector(disconnectFromDevice:completion:),"v32@0:8@16@?24")) fail(fallback);
    id<DisplayLink> manager = [cls sharedManager];
    if (!manager) fail(fallback);
    // Let the discovery service publish its current devices, including wired ones.
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:0.85];
    NSArray *available=nil, *linked=nil;
    do {
        available=manager.devices ?: @[];
        linked=manager.connectedDevices ?: @[];
        BOOL ready=NO;
        for (id d in [linked arrayByAddingObjectsFromArray:available]) {
            NSString *key=keyFor(d);
            if (key && (list || [key isEqual:args[2]])) { ready=YES; break; }
        }
        if (ready || [until timeIntervalSinceNow]<=0) break;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.14]];
    } while(1);
    NSMutableArray *rows=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    id target=nil;
    BOOL connected=NO;
    for (NSArray *group in @[linked,available]) {
        for (id<Tablet> d in group) {
            NSString *key=keyFor(d);
            if (!key || [seen containsObject:key]) continue;
            [seen addObject:key];
            BOOL active=(group==linked);
            NSString *name=d.name;
            if (![name isKindOfClass:NSString.class] || name.length==0) name=@"iPad";
            NSMutableDictionary *row=[@{@"id":key,@"name":name,@"connected":@(active)} mutableCopy];
            if (active && match(cls,@selector(configForDevice:),"@24@0:8@16")) {
                @try {
                    id<DisplayInfo> config=[manager configForDevice:d];
                    if (config && match(object_getClass(config),@selector(displayID),"@16@0:8")) {
                        id number=config.displayID;
                        if ([number isKindOfClass:NSNumber.class] && [number unsignedIntValue]>0) row[@"display"]=number;
                    }
                } @catch (NSException *ignored) {}
            }
            [rows addObject:row];
            if (!list && [key isEqual:args[2]]) { target=d; connected=active; }
        }
    }
    if (list) sendJSON(@{@"devices":rows});
    if (!target) fail(@"helper.missing");
    if (connected==start) sendJSON(@{@"devices":rows});
    void (^completion)(NSError *)=^(NSError *err){
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err) sendJSON(@{@"error":@"helper.error", @"code":@(err.code), @"detail":err.localizedDescription ?: @""});
            sendJSON(@{@"devices":@[]});
        });
    };
    if (start) [manager connectToDevice:target completion:completion];
    else [manager disconnectFromDevice:target completion:completion];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:29]];
    fail(@"helper.timeout");
}
int main(void) {
    @autoreleasepool {
        @try { execute(NSProcessInfo.processInfo.arguments); }
        @catch (NSException *exception) { fail(@"helper.exception"); }
    }
    return 1;
}
