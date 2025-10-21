const std = @import("std");
const xml = @import("./sxml_bindings.zig");

pub const Token = xml.SxmlTok;

const Self = @This();
parser: xml.Sxml,

pub fn init() Self {
    var parser: Self = .{
        .parser = undefined,
    };
    parser.reset();
    return parser;
}

pub fn reset(self: *Self) void {
    xml.sxml_init(&self.parser);
}

pub const ParseError = error{
    XMLInvalid,
    /// Parser ran out of input data - refill buffer with more XML text to continue parsing
    BufferDry,
    /// Parser has filled all the supplied tokens with data - provide more tokens for further output
    TokensFull,
};

/// You provide parse() with a buffer of XML text for parsing.
/// The parser will handle text data encoded in ascii, latin-1 and utf-8.
/// It should also work with other encodings that are acsii extensions.
///
/// parse() is reentrant.
/// In the case of return code error.BufferDry or error.TokensFull, you are expected to call the function again after resolving the problem to continue parsing.
pub fn parse(self: *Self, buffer: []const u8, tokensBuffer: []Token) ParseError!void {
    const res = xml.sxml_parse(&self.parser, buffer.ptr, @intCast(buffer.len), tokensBuffer.ptr, @intCast(tokensBuffer.len));
    return switch (res) {
        xml.SxmlErr.SXML_SUCCESS => {},
        xml.SxmlErr.SXML_ERROR_BUFFERDRY => error.BufferDry,
        xml.SxmlErr.SXML_ERROR_TOKENSFULL => error.TokensFull,
        xml.SxmlErr.SXML_ERROR_XMLINVALID => error.XMLInvalid,
    };
}

pub fn parseAlloc(self: *Self, allocator: std.mem.Allocator, input: *std.Io.Reader, comptime textBufferSizeOptional: ?usize, comptime tokenBufferSizeOptional: ?usize) ![]Token {
    const textBufferSize = textBufferSizeOptional orelse 4096;
    const tokenBufferSize = tokenBufferSizeOptional orelse 2048;

    var buf: std.ArrayListUnmanaged(Token) = .{};
    defer buf.deinit(allocator);

    var textBuffer: [textBufferSize]u8 = undefined;
    var tokenBuffer: [tokenBufferSize]Token = undefined;
    var done = false;
    var readMore = true;
    var readSize: usize = 0;
    while (!done) {
        if (readMore) {
            readMore = false;
            // reset position in read buffer
            self.parser.bufferpos = 0;
            // read in data
            readSize = try input.readSliceShort(&textBuffer);
            if (readSize < textBufferSize) {
                // reached end of input;
                done = true;
            }
        }

        self.parse(textBuffer[0..readSize], &tokenBuffer) catch |err| switch (err) {
            error.XMLInvalid => return err,
            error.BufferDry => {
                readMore = true;
            },
            error.TokensFull => {
                try buf.appendSlice(allocator, tokenBuffer[0..self.parser.ntokens]);
                // reset position in output buffer
                self.parser.ntokens = 0;
            },
        };
    }
    // read in the rest of the buffer
    try buf.appendSlice(allocator, tokenBuffer[0..self.parser.ntokens]);

    // reset state
    self.reset();

    return buf.toOwnedSlice(allocator);
}

test {
    std.testing.refAllDeclsRecursive(@This());
}

test parseAlloc {
    const input: []const u8 = "<example zero='' one='Hello there!' three='Me, Myself &amp; I' />";
    var reader = std.Io.Reader.fixed(input);

    var parser: Self = .init();
    const tokens = try parser.parseAlloc(std.testing.allocator, &reader, null, null);
    defer std.testing.allocator.free(tokens);

    // for (tokens, 0..) |token, idx| {
    //     std.debug.print("{d} - token: {t} ({d}) \"{s}\"\n", .{ idx, token.type, token.size, input[token.startpos..token.endpos] });
    // }

    // 0 - token: SXML_STARTTAG (7) "example"
    // 1 - token: SXML_CDATA (0) "zero"
    // 2 - token: SXML_CDATA (0) "one"
    // 3 - token: SXML_CHARACTER (0) "Hello there!"
    // 4 - token: SXML_CDATA (0) "three"
    // 5 - token: SXML_CHARACTER (0) "Me, Myself "
    // 6 - token: SXML_CHARACTER (0) "&amp;"
    // 7 - token: SXML_CHARACTER (0) " I"
    // 8 - token: SXML_ENDTAG (0) "example"

    try std.testing.expectEqual(xml.SxmlType.SXML_STARTTAG, tokens[0].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CDATA, tokens[1].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CDATA, tokens[2].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CHARACTER, tokens[3].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CDATA, tokens[4].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CHARACTER, tokens[5].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CHARACTER, tokens[6].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_CHARACTER, tokens[7].type);
    try std.testing.expectEqual(xml.SxmlType.SXML_ENDTAG, tokens[8].type);

    try std.testing.expectEqual(7, tokens[0].size);
    try std.testing.expectEqual(0, tokens[1].size);
    try std.testing.expectEqual(0, tokens[2].size);
    try std.testing.expectEqual(0, tokens[3].size);
    try std.testing.expectEqual(0, tokens[4].size);
    try std.testing.expectEqual(0, tokens[5].size);
    try std.testing.expectEqual(0, tokens[6].size);
    try std.testing.expectEqual(0, tokens[7].size);
    try std.testing.expectEqual(0, tokens[8].size);

    try std.testing.expectEqual(1, tokens[0].startpos);
    try std.testing.expectEqual(9, tokens[1].startpos);
    try std.testing.expectEqual(17, tokens[2].startpos);
    try std.testing.expectEqual(22, tokens[3].startpos);
    try std.testing.expectEqual(36, tokens[4].startpos);
    try std.testing.expectEqual(43, tokens[5].startpos);
    try std.testing.expectEqual(54, tokens[6].startpos);
    try std.testing.expectEqual(59, tokens[7].startpos);
    try std.testing.expectEqual(1, tokens[8].startpos);

    try std.testing.expectEqual(8, tokens[0].endpos);
    try std.testing.expectEqual(13, tokens[1].endpos);
    try std.testing.expectEqual(20, tokens[2].endpos);
    try std.testing.expectEqual(34, tokens[3].endpos);
    try std.testing.expectEqual(41, tokens[4].endpos);
    try std.testing.expectEqual(54, tokens[5].endpos);
    try std.testing.expectEqual(59, tokens[6].endpos);
    try std.testing.expectEqual(61, tokens[7].endpos);
    try std.testing.expectEqual(8, tokens[8].endpos);
}
