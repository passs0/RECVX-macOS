#import <Foundation/Foundation.h>
#include <stddef.h>
#include <string.h>

size_t recvx_macos_http_post(const char* url_str, const char* user_agent, const char* body,
                             char* reply, size_t capacity, double timeout_sec)
{
    @autoreleasepool {
        NSURL* url = [NSURL URLWithString:[NSString stringWithUTF8String:url_str]];
        if (!url || !reply || capacity == 0) return 0;

        NSMutableURLRequest* req = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:timeout_sec];
        [req setHTTPMethod:@"POST"];
        [req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
        if (user_agent && *user_agent) {
            [req setValue:[NSString stringWithUTF8String:user_agent] forHTTPHeaderField:@"User-Agent"];
        }
        [req setHTTPBody:[NSData dataWithBytes:body length:strlen(body)]];

        __block NSData* result = nil;
        __block NSInteger status = 0;
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        NSURLSessionDataTask* task = [[NSURLSession sharedSession] dataTaskWithRequest:req
            completionHandler:^(NSData* data, NSURLResponse* response, NSError* error) {
                if (!error && [response isKindOfClass:[NSHTTPURLResponse class]]) {
                    status = ((NSHTTPURLResponse*)response).statusCode;
                    if (status >= 200 && status < 300) result = data;
                }
                dispatch_semaphore_signal(sem);
            }];
        [task resume];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout_sec * NSEC_PER_SEC)));
        if (!result || result.length >= capacity) return 0;
        memcpy(reply, result.bytes, result.length);
        reply[result.length] = '\0';
        return result.length;
    }
}

size_t recvx_macos_http_get(const char* url_str, const char* user_agent,
                            unsigned char* data, size_t capacity, double timeout_sec)
{
    @autoreleasepool {
        NSURL* url = [NSURL URLWithString:[NSString stringWithUTF8String:url_str]];
        if (!url || !data || capacity == 0) return 0;

        NSMutableURLRequest* req = [NSMutableURLRequest requestWithURL:url
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:timeout_sec];
        [req setHTTPMethod:@"GET"];
        if (user_agent && *user_agent) {
            [req setValue:[NSString stringWithUTF8String:user_agent] forHTTPHeaderField:@"User-Agent"];
        }

        __block NSData* result = nil;
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        NSURLSessionDataTask* task = [[NSURLSession sharedSession] dataTaskWithRequest:req
            completionHandler:^(NSData* body, NSURLResponse* response, NSError* error) {
                if (!error && [response isKindOfClass:[NSHTTPURLResponse class]]) {
                    NSInteger status = ((NSHTTPURLResponse*)response).statusCode;
                    if (status == 200) result = body;
                }
                dispatch_semaphore_signal(sem);
            }];
        [task resume];
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout_sec * NSEC_PER_SEC)));
        if (!result || result.length >= capacity) return 0;
        memcpy(data, result.bytes, result.length);
        return result.length;
    }
}
