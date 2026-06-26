//! By convention, root.zig is the root source file when making a package.
const std = @import("std");
const Io = std.Io;

pub fn Make(comptime Vertex_t: type, comptime size: Vertex_t) type {
    return struct {
        pub const Vertex = Vertex_t;
        pub const graph_size: Vertex = size;
        pub const matrix_size = (graph_size * (graph_size - 1)) / 2;
        pub const Graph = struct {
            const Matrix = std.bit_set.StaticBitSet(matrix_size);
            matrix: Matrix,
            fn index(row: Vertex, col: Vertex) Vertex {
                const c: Vertex = @max(row, col);
                const r: Vertex = @min(row, col);
                std.debug.assert(c != r);
                std.debug.assert(0 <= r);
                std.debug.assert(c < graph_size);
                return ((c * (c - 1)) / 2) + r;
            }
            pub const empty: @This() = .{ .matrix = Matrix.empty };
            pub fn add_edge(self: *@This(), from: Vertex, to: Vertex) void {
                if (!@inComptime()) {
                    // std.debug.print("{any} {any}, {any}\n", .{ from, to, index(from, to) });
                }
                self.matrix.set(index(from, to));
            }
            pub const e = @This().add_edge;

            fn neighborhoodFilter(v: Vertex) Graph {
                std.debug.assert(v < graph_size);
                var m = empty;
                for (0..graph_size) |i| {
                    if (i == v) {
                        continue;
                    }

                    m.add_edge(@intCast(i), v);
                }
                return m;
            }

            const neighborhoodFilters: [graph_size]Graph = b: {
                var fs: [graph_size]Graph = undefined;
                for (0..graph_size) |i| {
                    fs[i] = neighborhoodFilter(i);
                }
                break :b fs;
            };

            pub fn localComplement(self: @This(), v: Vertex) @This() {
                var g = empty;
                for (0..graph_size) |i_| {
                    const i: Vertex = @intCast(i_);
                    if (i == v or !self.matrix.isSet(index(i, v))) {
                        continue;
                    }
                    for (0..i) |j_| {
                        const j: Vertex = @intCast(j_);
                        if (j == v or !self.matrix.isSet(index(j, v))) {
                            continue;
                        }

                        g.e(i, j);
                    }
                }
                // std.debug.print("{any}, {b:0>15}\n", .{ v, g.matrix.mask });
                return .{ .matrix = self.matrix.xorWith(g.matrix) };
            }

            pub fn hasEdge(self: @This(), v: Vertex) bool {
                return !self.matrix.intersectWith(neighborhoodFilters[v].matrix).eql(Matrix.empty);
            }

            pub fn subgraphOf(comptime self: @This(), other: @This()) bool {
                const g = comptime b: {
                    var g = empty;
                    for (0..graph_size) |u| {
                        if (!self.hasEdge(@intCast(u))) {
                            continue;
                        }

                        for (0..u) |v| {
                            if (!self.hasEdge(@intCast(v))) {
                                continue;
                            }
                            g.e(@intCast(u), @intCast(v));
                        }
                    }
                    break :b g;
                };

                return self.matrix.eql(other.matrix.intersectWith(g.matrix));
            }

            pub fn toDot(self: @This(), writer: *Io.Writer) !void {
                try writer.printAscii("graph G{ ", .{});
                for (0..graph_size) |i| {
                    for (0..i) |j| {
                        if (self.matrix.isSet(index(@intCast(i), @intCast(j)))) {
                            try writer.print("\"{any}\" -- \"{any}\";", .{ i, j });
                        }
                    }
                }
                try writer.printAscii("}", .{});
            }
        };

        const max_depth: usize = 5;

        const NopeErr = error{Nope};

        pub fn algorithm(g_: Graph, comptime target: Graph) !struct { lcs: [max_depth]?Vertex, g: Graph } {
            // std.debug.print("target: {b:0>15}\n", .{target.matrix.mask});
            const Stack = struct { items: [max_depth]?Vertex };
            var g = g_;
            var stack = Stack{ .items = @splat(null) };
            var depth: usize = 0;
            var deepest: usize = 1;
            while (true) {
                if (target.subgraphOf(g)) {
                    break;
                }
                // std.debug.print("do {any:4}, {any}, {any} {b:0>15}\n", .{ stack.items, depth, matrix_size, g.matrix.mask });
                // Unroll this last iteration?
                if (depth == deepest) {
                    depth -= 1;
                    if (stack.items[depth]) |i| {
                        g = g.localComplement(i);
                    }
                    continue;
                }
                if (stack.items[depth] == graph_size - 1) {
                    stack.items[depth] = null;
                    if (depth == 0) {
                        std.debug.assert(g.matrix.eql(g_.matrix));
                        if (deepest == max_depth) {
                            return error.Nope;
                        }
                        deepest += 1;
                        continue;
                    }
                    depth -= 1;
                    if (stack.items[depth]) |i| {
                        g = g.localComplement(i);
                    }
                    continue;
                }
                const val: Vertex = @intCast(@as(isize, stack.items[depth] orelse -1) + 1);
                stack.items[depth] = val;
                g = g.localComplement(val);
                depth += 1;
            }
            return .{ .lcs = stack.items, .g = g };
        }
    };
}
