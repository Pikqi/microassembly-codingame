const std = @import("std");
const Allocator = std.mem.Allocator;

const MicroAssemblerError = error{
    BadInput,
    RegisterOutOfBound,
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

        return ma;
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

    pub fn addInstructionAndInterpret(self: *MicroAssembler, instruction: []const u8) !void {
        try self.instructions.append(instruction);
        try self.interpret(instruction);
    }

    pub fn interpret(self: *MicroAssembler, instruction: []const u8) !void {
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

            else => {},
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

fn test_case(input: []const u8, expected: [4]i64) !void {
    var ma = try MicroAssembler.initAndRun(std.testing.allocator, input);
    defer ma.deinit();

    try std.testing.expectEqualSlices(i64, &expected, &ma.getRegisters());
}
