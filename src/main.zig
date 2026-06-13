const std = @import("std");
const curl = @import("curl");
const zigcurl = @import("zigcurl");

const Io = std.Io;
const Allocator = std.mem.Allocator;
const print = std.debug.print;

const Response = struct {
    data: [*]u8,
    nbytes: u16,
};

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    if (args.len < 2) {
        return error.NoArgumentGivent;
    }

    const addr = args[1];
    const n_alloc = 100;
    const allocation = try init.gpa.alloc(u8, n_alloc);
    defer init.gpa.free(allocation);
    var response: Response = .{ .data = allocation.ptr, .nbytes = 0 };

    const handle: *curl.CURL = curl.curl_easy_init() orelse return error.CurlInitError;
    defer curl.curl_easy_cleanup(handle);

    _ = curl.curl_easy_setopt(handle, curl.CURLOPT_URL, addr.ptr);
    _ = curl.curl_easy_setopt(handle, curl.CURLOPT_FOLLOWLOCATION, @as(c_long, 1));
    _ = curl.curl_easy_setopt(handle, curl.CURLOPT_WRITEFUNCTION, write_data);
    _ = curl.curl_easy_setopt(handle, curl.CURLOPT_WRITEDATA, @as(*anyopaque, @ptrCast(&response)));

    print("curling: {s}\n", .{addr});

    const result = curl.curl_easy_perform(handle);
    if (result != curl.CURLE_OK) {
        std.log.err("{s}\n", .{curl.curl_easy_strerror(result)});
        return error.CurlError;
    }

    print("received response:\n{s}\n", .{response.data[0..response.nbytes]});
}

fn write_data(ptr: [*c]u8, size_t: usize, nmemb: usize, userdata: *anyopaque) callconv(.c) usize {
    _ = size_t;

    const resp: *Response = @ptrCast(@alignCast(userdata));
    const dst = resp.data[resp.nbytes .. resp.nbytes + nmemb];
    const src = ptr[0..nmemb];
    @memcpy(dst, src);

    resp.nbytes = std.math.add(u16, resp.nbytes, @intCast(nmemb)) catch {
        @panic("overflow");
    };

    print("written: {} bytes\n", .{nmemb});
    return nmemb;
}
