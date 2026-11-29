package main

import "core:fmt"

TypeContext :: struct {
	variables:  map[uint]TypeID,
	symbols:    ^SymbolTable,
	tree_nodes: ^[dynamic]ASTNode,
}

create_type_context :: proc(parser_context: ^ParserContext) -> TypeContext {
	type_context := TypeContext{}
	type_context.variables = make(map[uint]TypeID)
	type_context.symbols = parser_context.symbols
	type_context.tree_nodes = &parser_context.tree_nodes

	return type_context
}

destroy_type_context :: proc(self: ^TypeContext) {
	delete(self.variables)
}

CoreType :: enum {
	NUM,
	TXT,
	STR,
	FN,
	AUTO,
	UNKNOWN,
}

TypeID :: struct {
	type: CoreType,
	data: uint,
}

TypeStatus :: enum {
	SUCCESS,
	TYPE_MISMATCH,
	UNKNOWN_TYPE,
}

type_check_tree :: proc(self: ^TypeContext) -> TypeStatus {
	_, ok := type_check_node(self, &self.tree_nodes[0])
	return ok
}

type_check_node :: proc(self: ^TypeContext, current_node: ^ASTNode) -> (TypeID, TypeStatus) {
	lhs_type := TypeID { .UNKNOWN, 0 }

	fmt.printfln("{}", current_node^);

	#partial switch current_node.type {
	case:
		break
	case .PROGRAM ..= .BLOCK:
		for child_index in current_node.children {
			_, status := type_check_node(self, &self.tree_nodes[child_index])

			if status != .SUCCESS {
				fmt.println("Bruh")
			}
		}

		return lhs_type, .SUCCESS
	case .FUNCTION:
		lhs_type = { .FN, 0 }

		_, status := type_check_node(self, &self.tree_nodes[current_node.children[1]])

		return lhs_type, .SUCCESS
	case .DEFINE_CONST ..= .DEFINE:
		identifier_index := self.tree_nodes[current_node.children[0]].data
		type_identifier := get_symbol(self.symbols, current_node.data)
		defined_type := string_to_core_type(type_identifier)

		self.variables[identifier_index] = {
			defined_type,
			defined_type != .AUTO ? NO_SYMBOL_INDEX : identifier_index,
		}

		if current_node.type == .DEFINE do break

		fallthrough
	case .SET:
		identifier_index := self.tree_nodes[current_node.children[0]].data

		lhs_type = self.variables[identifier_index]
	case .OPERATOR:
		lhs_type = { .AUTO, NO_SYMBOL_INDEX }
	case .NEGATIVE:
		value_node := &self.tree_nodes[current_node.children[0]]

		return type_check_node(self, value_node)
	case .IDENTIFIER:
		ok: bool
		lhs_type, ok = self.variables[current_node.data]

		fmt.println(get_symbol(self.symbols, current_node.data))

		if !ok {
			fmt.println("Variable not found!")

			return { .UNKNOWN, 0 }, .UNKNOWN_TYPE
		}

		return lhs_type, .SUCCESS
	case .CONSTANT:
		value := get_symbol(self.symbols, current_node.data)
		lhs_type = { constant_to_core_type(value[0]), 0 }

		return lhs_type, .SUCCESS
	}

	for child_index in current_node.children {
		checked_type, status := type_check_node(self, &self.tree_nodes[child_index])

		if status != .SUCCESS {
			fmt.println("Oh no, something went wrong!")

			return lhs_type, status
		}

		if checked_type.type != lhs_type.type && lhs_type.type != .AUTO {
			fmt.printfln("{}", current_node^)
			fmt.printfln("Type Mismatch! {} {}", lhs_type.type, checked_type.type)

			return lhs_type, .TYPE_MISMATCH
		}

		if lhs_type.type == .AUTO {
			lhs_type.type = checked_type.type

			if lhs_type.data != NO_SYMBOL_INDEX {
				self.variables[lhs_type.data] = lhs_type
			}
		}
	}

	return lhs_type, .SUCCESS
}

constant_to_core_type :: proc(c: u8) -> CoreType {
	switch c {
	case:
		return .NUM
	case '"':
		return .STR
	case 's':
		return .TXT
	}
}

string_to_core_type :: proc(s: string) -> CoreType {
	switch s {
	case "num":
		return .NUM
	case "txt":
		return .TXT
	case "str":
		return .STR
	case "auto":
		return .AUTO
	}

	return .UNKNOWN
}
