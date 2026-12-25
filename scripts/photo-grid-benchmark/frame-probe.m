// Frame probe injected with DYLD_INSERT_LIBRARIES: logs every main-thread display-link interval with wall-clock time.
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>

@interface GUFrameProbe : NSObject
@end

@implementation GUFrameProbe {
	CFTimeInterval _last;
	FILE *_file;
}

- (instancetype)initWithPath:(NSString *)path {
	if ((self = [super init])) {
		_file = fopen(path.fileSystemRepresentation, "a");
		setvbuf(_file, NULL, _IOLBF, 0);
	}
	return self;
}

- (void)tick:(CADisplayLink *)link {
	CFTimeInterval now = link.timestamp;
	if (_last > 0) {
		fprintf(_file, "F %.6f %.3f %.3f\n", NSDate.date.timeIntervalSince1970, (now - _last) * 1000, link.duration * 1000);
	}
	_last = now;
}
@end

static GUFrameProbe *probe;

__attribute__((constructor)) static void GUFrameProbeStart(void) {
	NSString *path = NSProcessInfo.processInfo.environment[@"GU_FRAMES"];
	if (path.length == 0) return;
	dispatch_async(dispatch_get_main_queue(), ^{
		probe = [[GUFrameProbe alloc] initWithPath:path];
		CADisplayLink *link = [CADisplayLink displayLinkWithTarget:probe selector:@selector(tick:)];
		[link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
	});
}
