#import "VDLocalServer.h"
#include <sys/socket.h>
#include <sys/select.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <string.h>
#include <strings.h>
#include <stdio.h>

#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif

static void SendAll(int fd, const void *bytes, size_t len) {
    const char *p = bytes;
    while (len) {
        ssize_t n = send(fd, p, len, MSG_NOSIGNAL);
        if (n <= 0) return;
        p += n;
        len -= (size_t)n;
    }
}

@implementation VDLocalServer

- (id)init {
    if ((self = [super init])) _fd = -1;
    return self;
}

- (BOOL)serve:(NSString *)playlist {
    @synchronized (self) { _body = [[playlist dataUsingEncoding:NSUTF8StringEncoding] copy]; }
    return [self restart];
}

- (BOOL)restart {
    [self stop];
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof yes);
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof addr);
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(_port);
    socklen_t len = sizeof addr;
    int bound = -1;
    for (int i = 0; i < 10 && bound; i++) {
        bound = bind(fd, (struct sockaddr *)&addr, sizeof addr);
        if (bound) usleep(50000);
    }
    if (bound || listen(fd, 8) ||
        getsockname(fd, (struct sockaddr *)&addr, &len)) {
        close(fd);
        return NO;
    }
    @synchronized (self) {
        _port = ntohs(addr.sin_port);
        _fd = fd;
        _generation++;
        [NSThread detachNewThreadSelector:@selector(loop:) toTarget:self
                               withObject:[NSArray arrayWithObjects:[NSNumber numberWithInt:fd],
                                           [NSNumber numberWithInt:_generation], nil]];
    }
    return YES;
}

- (void)stop {
    @synchronized (self) {
        _generation++;
        if (_fd >= 0) {
            shutdown(_fd, SHUT_RDWR);   // đánh thức select() ở luồng cũ để nhả cổng ngay
            close(_fd);
        }
        _fd = -1;
    }
}

- (NSURL *)URL {
    return [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%d/play.m3u8", _port]];
}

- (void)loop:(NSArray *)args {
    int fd = [[args objectAtIndex:0] intValue], generation = [[args objectAtIndex:1] intValue];
    for (;;) {
        @autoreleasepool {
            fd_set set;
            FD_ZERO(&set);
            FD_SET(fd, &set);
            struct timeval wait = { 0, 500000 };
            int ready = select(fd + 1, &set, NULL, NULL, &wait);
            NSData *body;
            int client = -1;
            @synchronized (self) {
                if (generation != _generation || ready < 0) return;
                if (ready > 0) client = accept(fd, NULL, NULL);
                body = _body;
            }
            if (client >= 0) [self answer:client body:body];
        }
    }
}

- (void)answer:(int)client body:(NSData *)body {
    struct timeval limit = { 3, 0 };
    setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
    setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof limit);
#ifdef SO_NOSIGPIPE
    int yes = 1;
    setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
#endif
    char req[4096];
    size_t used = 0;
    while (used < sizeof req - 1) {
        ssize_t n = recv(client, req + used, sizeof req - 1 - used, 0);
        if (n <= 0) break;
        used += (size_t)n;
        req[used] = 0;
        if (strstr(req, "\r\n\r\n")) break;
    }
    req[used] = 0;

    size_t total = [body length], from = 0, to = total ? total - 1 : 0;
    BOOL partial = NO;
    const char *range = strcasestr(req, "\r\nRange: bytes=");
    if (range && total) {
        unsigned long a = 0, b = 0;
        int n = sscanf(range + 15, "%lu-%lu", &a, &b);
        if (n >= 1 && a < total) {
            from = a;
            if (n == 2 && b >= a && b < total) to = b;
            partial = YES;
        }
    }
    size_t count = total ? to - from + 1 : 0;
    NSMutableString *head = [NSMutableString stringWithString:partial ? @"HTTP/1.1 206 Partial Content\r\n" : @"HTTP/1.1 200 OK\r\n"];
    [head appendFormat:@"Content-Type: application/vnd.apple.mpegurl\r\nAccept-Ranges: bytes\r\nContent-Length: %lu\r\n", (unsigned long)count];
    if (partial) [head appendFormat:@"Content-Range: bytes %lu-%lu/%lu\r\n", (unsigned long)from, (unsigned long)to, (unsigned long)total];
    [head appendString:@"Connection: close\r\n\r\n"];
    const char *h = [head UTF8String];
    SendAll(client, h, strlen(h));
    if (strncmp(req, "HEAD", 4) != 0) SendAll(client, (const char *)[body bytes] + from, count);
    close(client);
}
@end
