const std = @import("std");
const Allocator = std.mem.Allocator;

const MicroAssemblerError = error{
    BadInput,
    RegisterOutOfBound,
    JumpOutOfBounds,
};

const Instruction = enum {
    MOV,
    ADD,
    SUB,
    JNE,
};
const Register = enum {
    A,
    B,
    C,
    D,
};

const str2reg = std.static_string_map.StaticStringMap(Register).initComptime(&.{
    .{ "a", Register.A },
    .{ "b", Register.B },
    .{ "c", Register.C },
    .{ "d", Register.D },
});

const ssm = std.static_string_map.StaticStringMap(Instruction).initComptime(&.{
    .{ "MOV", Instruction.MOV },
    .{ "ADD", Instruction.ADD },
    .{ "SUB", Instruction.SUB },
    .{ "JNE", Instruction.JNE },
});
const MicroAssembler = struct {
    a: i64,
    b: i64,
    c: i64,
    d: i64,
    pc: usize = 0,
    has_jumped: bool = false,
    instructions: std.array_list.Managed([]const u8),

    pub fn init(alloc: Allocator) MicroAssembler {
        return MicroAssembler{ .a = 0, .b = 0, .c = 0, .d = 0, .instructions = std.array_list.Managed([]const u8).init(alloc) };
    }
    pub fn initAndRun(alloc: Allocator, all_instructions: []const u8) !MicroAssembler {
        var ma = MicroAssembler.init(alloc);

        var line_iter = std.mem.tokenizeAny(u8, all_instructions, "\n");
        const first_line = line_iter.next() orelse return MicroAssemblerError.BadInput;
        var first_line_iter = std.mem.tokenizeAny(u8, first_line, " ");
        inline for (0..4) |j| {
            const str = first_line_iter.next() orelse return MicroAssemblerError.BadInput;
            try ma.setRegisterFromIndex(j, try std.fmt.parseInt(i64, str, 10));
        }
        const number_of_instructions_str = line_iter.next() orelse return MicroAssemblerError.BadInput;
        const number_of_instructions = try std.fmt.parseInt(usize, number_of_instructions_str, 10);
        _ = number_of_instructions; // autofix

        while (line_iter.next()) |instruction| {
            try ma.addInstructionAndInterpret(instruction);
        }
        try ma.run();

        return ma;
    }

    pub fn addInstructionAndInterpret(self: *MicroAssembler, instruction: []const u8) !void {
        try self.instructions.append(instruction);
    }

    pub fn run(self: *MicroAssembler) !void {
        self.pc = 0;
        while (self.pc < self.instructions.items.len) {
            try self.interpret(self.instructions.items[self.pc]);
            if (self.has_jumped) {
                self.has_jumped = false;
            } else {
                self.pc += 1;
            }
        }
    }

    pub fn interpret(self: *MicroAssembler, instruction: []const u8) anyerror!void {
        var iter = std.mem.tokenizeAny(u8, instruction, " ");
        const instruction_str = iter.next() orelse return MicroAssemblerError.BadInput;
        const first = iter.next();
        const second = iter.next();
        const third = iter.next();

        const instruction_type = ssm.get(instruction_str) orelse return MicroAssemblerError.BadInput;
        switch (instruction_type) {
            .MOV => {
                const dest = getRegisterIntFromString(first.?) orelse return MicroAssemblerError.BadInput;
                const value = try self.getValueFromString(second.?);

                self.mov(dest, value);
            },
            .ADD => {
                const dest = getRegisterIntFromString(first.?) orelse return MicroAssemblerError.BadInput;
                const value1 = try self.getValueFromString(second.?);
                const value2 = try self.getValueFromString(third.?);

                self.add(dest, value1, value2);
            },
            .SUB => {
                const dest = getRegisterIntFromString(first.?) orelse return MicroAssemblerError.BadInput;
                const value1 = try self.getValueFromString(second.?);
                const value2 = try self.getValueFromString(third.?);

                self.sub(dest, value1, value2);
            },
            .JNE => {
                const imm = try self.getValueFromString(first.?);
                const src = try self.getValueFromString(second.?);
                const dest = try self.getValueFromString(third.?);

                try self.jne(imm, src, dest);
            },
        }
    }
    pub fn mov(self: *MicroAssembler, dest: Register, value: i64) void {
        const r = self.getRegisterPtr(dest);
        r.* = value;
    }
    pub fn add(self: *MicroAssembler, dest: Register, a: i64, b: i64) void {
        const r = self.getRegisterPtr(dest);
        r.* = a + b;
    }
    pub fn sub(self: *MicroAssembler, dest: Register, a: i64, b: i64) void {
        const r = self.getRegisterPtr(dest);
        r.* = a - b;
    }
    pub fn jne(self: *MicroAssembler, inn: i64, a: i64, b: i64) !void {
        if (a != b) {
            if (self.instructions.items.len <= inn) {
                return MicroAssemblerError.JumpOutOfBounds;
            }
            self.pc = @intCast(inn);
            self.has_jumped = true;
        }
    }

    pub fn getRegisterPtr(self: *MicroAssembler, r: Register) *i64 {
        return switch (r) {
            .A => &self.a,
            .B => &self.b,
            .C => &self.c,
            .D => &self.d,
        };
    }

    pub fn dump(self: *const MicroAssembler) void {
        std.debug.print("{d} {d} {d} {d}", .{ self.a, self.b, self.c, self.d });
    }
    pub fn getRegisters(self: *const MicroAssembler) [4]i64 {
        return [4]i64{ self.a, self.b, self.c, self.d };
    }
    fn getRegisterIntFromString(str: []const u8) ?Register {
        return str2reg.get(str);
    }
    fn getValueFromString(self: *MicroAssembler, str: []const u8) !i64 {
        const register = getRegisterIntFromString(str);
        if (register) |r| {
            return self.getRegisterPtr(r).*;
        }
        return try std.fmt.parseInt(i64, str, 10);
    }
    fn setRegisterFromIndex(self: *MicroAssembler, i: usize, value: i64) MicroAssemblerError!void {
        switch (i) {
            0 => {
                self.a = value;
            },
            1 => {
                self.b = value;
            },
            2 => {
                self.c = value;
            },
            3 => {
                self.d = value;
            },
            else => return MicroAssemblerError.RegisterOutOfBound,
        }
    }

    pub fn deinit(self: *MicroAssembler) void {
        self.instructions.deinit();
    }
};

test "MOV" {
    const txt =
        \\1 2 3 -4
        \\2
        \\MOV b 3
        \\MOV c a
    ;
    const expected = [4]i64{ 1, 3, 1, -4 };
    try test_case(txt, expected);
}

test "ADD" {
    const txt =
        \\2 3 4 5
        \\3
        \\ADD a b 1
        \\ADD b 2 7
        \\ADD c a b
    ;
    const expected = [4]i64{ 4, 9, 13, 5 };
    try test_case(txt, expected);
}

test "SUB" {
    const txt =
        \\14 2 21 9
        \\3
        \\SUB a a a
        \\SUB d 12 a
        \\SUB b 15 3
    ;
    const expected = [4]i64{ 0, 12, 21, 12 };
    try test_case(txt, expected);
}

test "JNE" {
    const txt =
        \\3 5 7 9
        \\2
        \\SUB b b 1
        \\JNE 0 b 0
    ;
    const expected = [4]i64{ 3, 0, 7, 9 };
    try test_case(txt, expected);
}

test "negative values" {
    const txt =
        \\0 -2 -3 -4
        \\4
        \\MOV a -1
        \\SUB b c -3
        \\ADD d d -1
        \\JNE 2 d -10
    ;
    const expected = [4]i64{ -1, 0, -3, -10 };
    try test_case(txt, expected);
}

test "Calculating sum of 1..N" {
    const txt =
        \\0 10 0 0
        \\3
        \\ADD a a b
        \\SUB b b 1
        \\JNE 0 b 0     
    ;
    const expected = [4]i64{ 55, 0, 0, 0 };
    try test_case(txt, expected);
}

test "nested loops" {
    const txt =
        \\1 3 3 7
        \\9
        \\MOV a 10
        \\MOV b 5
        \\MOV c b
        \\SUB c c 1
        \\ADD a a c
        \\JNE 3 c 0
        \\SUB b b 1
        \\JNE 2 b c
        \\SUB d 0 d
    ;
    const expected = [4]i64{ 30, 0, 0, -7 };
    try test_case(txt, expected);
}

test "Multiplication and jump over instruction" {
    const txt =
        \\0 7 5 3
        \\13
        \\ADD a a b
        \\SUB c c 1
        \\JNE 0 c 0
        \\MOV b a
        \\SUB c d 1
        \\ADD a a b
        \\SUB c c 1
        \\JNE 5 c 0
        \\SUB b 0 d
        \\JNE 11 a -105
        \\MOV a 0
        \\ADD d d b
        \\SUB b b b
    ;
    const expected = [4]i64{ 105, 0, 0, 0 };
    try test_case(txt, expected);
}

fn test_case(input: []const u8, expected: [4]i64) !void {
    var ma = try MicroAssembler.initAndRun(std.testing.allocator, input);
    defer ma.deinit();

    try std.testing.expectEqualSlices(i64, &expected, &ma.getRegisters());
}
