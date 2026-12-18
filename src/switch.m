#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <libproc.h>
#import <unistd.h>
#import <math.h>

// No screen capture, input hooks or network access.
enum Signal { Unknown=-1, Local=0, Remote=1, Third=2 };
static int signalUU(void) {
    CFDictionaryRef raw=NULL;
    if (IOPMCopyAssertionsByProcess(&raw)!=kIOReturnSuccess || !raw) return Unknown;
    NSDictionary *all=CFBridgingRelease(raw);
    if(!all.count) return Unknown;
    for(NSNumber *pid in all) for(NSDictionary *a in all[pid]) {
        if(![a[(__bridge NSString *)kIOPMAssertionTypeKey] isEqual:@"PreventUserIdleDisplaySleep"] ||
           ![a[(__bridge NSString *)kIOPMAssertionNameKey] isEqual:@"UURemote Disable Display Sleep"]) continue;
        char path[PROC_PIDPATHINFO_MAXSIZE]={};
        if(proc_pidpath(pid.intValue,path,sizeof path)<=0) return Unknown;
        if(strcmp(path,"/Applications/UURemote.app/Contents/Helpers/UURemoteServer")==0) return Remote;
        return Unknown;
    }
    return Local;
}
static NSString *keyOf(CGDirectDisplayID d) {
    return [NSString stringWithFormat:@"%x-%x-%x",CGDisplayVendorNumber(d),
            CGDisplayModelNumber(d),CGDisplaySerialNumber(d)];
}
static CGDirectDisplayID single(void) {
    uint32_t n=0; CGDirectDisplayID a[2]={};
    if(CGGetOnlineDisplayList(2,a,&n)!=kCGErrorSuccess || n!=1 ||
       !CGDisplayIsMain(a[0]) || !CGDisplayIsActive(a[0]) ||
       CGDisplayIsInMirrorSet(a[0]) || CGDisplayRotation(a[0])!=0 ||
       CGDisplayIsBuiltin(a[0])) return 0;
    return a[0];
}
typedef struct {int w,h,hz;} Mode;
static Mode remote={2560,1600,60}, home={3440,1440,60};
static NSString *deviceKey, *expectedID;
static BOOL matches(CGDisplayModeRef m,Mode t) {
    return m && CGDisplayModeGetWidth(m)==t.w && CGDisplayModeGetHeight(m)==t.h &&
        CGDisplayModeGetPixelWidth(m)==t.w && CGDisplayModeGetPixelHeight(m)==t.h &&
        fabs(CGDisplayModeGetRefreshRate(m)-t.hz)<0.05;
}
static NSString *placer(NSString *argument) {
    NSTask *task=[NSTask new];
    NSString *base=[NSBundle mainBundle].executablePath.stringByDeletingLastPathComponent;
    task.executableURL=[NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"displayplacer"]];
    task.arguments=@[argument];
    NSPipe *pipe=[NSPipe pipe]; task.standardOutput=pipe;
    if(![task launchAndReturnError:nil])return nil;
    NSData *data=[pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if(task.terminationStatus!=0)return nil;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}
static NSString *screenID(NSString *list) {
    NSString *prefix=@"Persistent screen id: ";
    if(![list hasPrefix:prefix] || [list componentsSeparatedByString:prefix].count!=2)return nil;
    NSString *s=[[list componentsSeparatedByString:@"\n"].firstObject substringFromIndex:prefix.length];
    return [[NSUUID alloc] initWithUUIDString:s].UUIDString;
}
static BOOL available(NSString *list,Mode t) {
    NSString *wanted=[NSString stringWithFormat:@" res:%dx%d hz:%d ",t.w,t.h,t.hz];
    for(NSString *l in [list componentsSeparatedByString:@"\n"])
        if([l containsString:@"mode "] && [l containsString:wanted] && ![l containsString:@"scaling:on"] && ![l containsString:@"Unsafe"])return YES;
    return NO;
}
static int current(CGDirectDisplayID d) {
    if(!d || ![keyOf(d) isEqual:deviceKey]) return Unknown;
    CGDisplayModeRef m=CGDisplayCopyDisplayMode(d);
    if(!m)return Unknown;
    int state=matches(m,remote)?Remote:matches(m,home)?Local:Third;
    CGDisplayModeRelease(m); return state;
}
static int report(void) {
    CGDirectDisplayID d=single();
    if(!d){puts("skip: require one active unmirrored external main screen"); return 2;}
    CGDisplayModeRef m=CGDisplayCopyDisplayMode(d);
    if(!m)return 2;
    NSString *list=placer(@"list"); BOOL a=available(list,remote),b=available(list,home);
    int sig=signalUU();
    printf("screenID=%s ",(screenID(list)?:@"missing").UTF8String);
    printf("deviceKey=%s vendor=%x model=%x logical=%zux%zu pixels=%zux%zu hz=%.2f remote60=%d home%d=%d uu=%d\n",
           keyOf(d).UTF8String, CGDisplayVendorNumber(d),CGDisplayModelNumber(d),
           CGDisplayModeGetWidth(m),CGDisplayModeGetHeight(m),
           CGDisplayModeGetPixelWidth(m),CGDisplayModeGetPixelHeight(m),
           CGDisplayModeGetRefreshRate(m),!!a,home.hz,!!b,sig);
    CGDisplayModeRelease(m);
    return 0;
}
static BOOL commit(CGDirectDisplayID d, Mode mode, NSString *ident) {
    if(!ident || single()!=d || ![keyOf(d) isEqual:deviceKey])return NO;
    NSString *arg=[NSString stringWithFormat:@"id:%@ res:%dx%d hz:%d scaling:off origin:(0,0) degree:0",ident,mode.w,mode.h,mode.hz];
    return placer(arg)!=nil;
}
// UU can restore a stale macOS mode number after the available mode list changes.
// Allow a third mode only at a real session edge on the same screen, not at idle startup.
static BOOL maySwitch(int from, int wanted, BOOL automatic, BOOL edge) {
    return from==Local || from==Remote || (from==Third && automatic && (edge || wanted==Remote));
}
static int change(int wanted, BOOL automatic, BOOL edge) {
    CGDirectDisplayID d=single();
    int from=current(d);
    if(from==Unknown){puts("skip: display unavailable");return 10;}
    if(!maySwitch(from,wanted,automatic,edge)){
        puts("skip: unexpected display or manual mode");return 2;
    }
    if(from==wanted){puts("already matched");return 0;}
    NSString *list=placer(@"list"); BOOL a=available(list,remote),b=available(list,home);
    BOOL ok=NO;
    CGDisplayModeRef prior=CGDisplayCopyDisplayMode(d);
    if(!prior)return 10;
    // Keep the mode object only for this transaction. Never persist mode numbers.
    NSString *ident=screenID(list);
    if(![ident isEqual:expectedID] || !a || !b){CGDisplayModeRelease(prior);puts("skip: mode unavailable");return 10;}
    else if(current(single())!=from || (automatic && signalUU()!=wanted)) puts("skip: conditions changed");
    else {
        BOOL accepted=commit(d,wanted==Remote?remote:home,ident);
        sleep(2);
        ok=current(single())==wanted;
        if(!accepted && !ok) puts("mode request rejected");
        if(!ok && single()==d && current(d)!=Unknown &&
            [screenID(placer(@"list")) isEqual:expectedID]) {
            CGDisplayModeRef now=CGDisplayCopyDisplayMode(d);
            BOOL changed=now && !CFEqual(now,prior);
            CGDisplayModeRelease(now);
            if(changed && single()==d && [keyOf(d) isEqual:deviceKey]) {
                puts("verification failed, restoring previously observed mode once");
                CGError err=CGDisplaySetDisplayMode(d,prior,NULL);
                sleep(2);
                CGDisplayModeRef restored=CGDisplayCopyDisplayMode(d);
                puts(err==kCGErrorSuccess && restored && CFEqual(restored,prior)
                     ? "rollback verified" : "rollback unconfirmed, check System Settings");
                if(restored)CGDisplayModeRelease(restored);
            }
        }
    }
    CGDisplayModeRelease(prior);
    return ok?0:3;
}
typedef struct { int stable,candidate,count; } Gate;
static int step(Gate *g,int s) {
    if(s==Unknown){g->candidate=Unknown;g->count=0;return Unknown;}
    if(s!=g->candidate){g->candidate=s;g->count=1;} else if(g->count<10) g->count++;
    // Every 3 seconds. Wait for one more active sample or six more idle samples.
    if(g->count<(s==Remote?2:7) || g->stable==s) return Unknown;
    g->stable=s; return s;
}
static int selftest(void) {
    Gate g={Unknown,Unknown,0};
    int seq[]={1,1,1,0,0,-1,0,0,1,0,0,0,0,0,0,0,0,1,1,1};
    for(int i=0;i<20;i++) if(step(&g,seq[i])!=(i==1||i==18?Remote:i==15?Local:Unknown))return 4;
    NSString *onlyHi=@"  mode 129: res:2560x1600 hz:60 color_depth:8 scaling:on";
    NSString *one=@"  mode 128: res:2560x1600 hz:60 color_depth:8";
    if(available(onlyHi,remote)||!available(one,remote)||available(one,home))return 5;
    if(available([one stringByAppendingString:@" Unsafe"],remote) ||
       available(@"mode 1: res:2560x1600 hz:120 color_depth:8",remote))return 8;
    NSString *mock=@"Persistent screen id: 00000000-0000-0000-0000-000000000000\n";
    if(!screenID(mock) || screenID([mock stringByAppendingString:mock]) || screenID(@""))return 9;
    Gate idle={Unknown,Unknown,0};
    for(int i=0;i<9;i++) if(step(&idle,Local)!=(i==6?Local:Unknown))return 6;
    if(maySwitch(Unknown,Remote,YES,YES) || !maySwitch(Third,Local,YES,YES) || maySwitch(Third,Local,YES,NO) ||
        maySwitch(Third,Remote,NO,NO) || !maySwitch(Third,Remote,YES,YES))return 7;
    puts("PASS: stale mode after disconnect, idle protection, active, steady state, loss, unknown, reconnect, stable disconnect, reconnect");return 0;
}
int main(int argc,const char**argv) {
 @autoreleasepool {
    setbuf(stdout,NULL);
    if(argc==2 && !strcmp(argv[1],"test")) return selftest();
    if(argc<3 || (strcmp(argv[2],"60") && strcmp(argv[2],"100")))return 64;
    home.hz=atoi(argv[2]);
    if(!strcmp(argv[1],"probe"))return report();
    if(argc!=5)return 64;
    expectedID=[NSString stringWithUTF8String:argv[4]];
    deviceKey=[NSString stringWithUTF8String:argv[3]];
    if(!strcmp(argv[1],"home"))return change(Local,NO,NO);
    if(strcmp(argv[1],"watch"))return 64;
    Gate g={Unknown,Unknown,0};
    int attempts=0, last=Unknown;
    for(;;) {
        @autoreleasepool {
            int previous=g.stable;
            int desired=step(&g,signalUU());
            if(desired!=Unknown) {
                printf("%s request=%s ",[NSDate date].description.UTF8String,desired?"remote":"home");
                int result=change(desired,YES,previous!=Unknown);
                if(last!=desired){attempts=0;last=desired;}
                // Re-probe only before any write, at most twice. Never retry an applied change.
                if(result==10 && attempts++<2)g.stable=previous;
                else attempts=0;
                printf("result=%d\n",result);
            }
        }
        sleep(3);
    }
 }
}
