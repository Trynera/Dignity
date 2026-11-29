package main

import "core:fmt"
import "core:strings"

/*
	The data on each node can be multiple things,
	specifically for identifiers it is a symbol index!
*/

ParserContext :: struct {
	symbols:    ^SymbolTable,
	tokens:     ^TokenTable,
	tree_nodes: [dynamic]ASTNode,
}

create_parser_context :: proc(tokenizer_context: ^TokenizerContext) -> ParserContext {
	parser_context := ParserContext{}
	parser_context.symbols = &tokenizer_context.symbols
	parser_context.tokens = &tokenizer_context.tokens
	parser_context.tree_nodes = make([dynamic]ASTNode, 1)

	return parser_context
}

destroy_parser_context :: proc(self: ^ParserContext) {
	for &node in self.tree_nodes {
		destroy_node(&node)
	}

	if self.tree_nodes != nil {
		delete(self.tree_nodes)
	}
}

NodeType :: enum {
	PROGRAM,
	BLOCK,
	FUNCTION,
	IDENTIFIER,
	DEFINE_CONST,
	DEFINE_SET,
	DEFINE,
	SET,
	OPERATOR,
	NEGATIVE,
	CONSTANT,
	ARGUMENT,
}

NodeIndex :: int

ASTNode :: struct {
	children: [dynamic]NodeIndex,
	type:     NodeType,
	data:     uint,
}

ParserStatus :: enum {
	SUCCESS,
	FAILURE,
}

create_node :: proc(type: NodeType, data: uint = 0, children := []NodeIndex{}) -> ASTNode {
	node := ASTNode {
		children = make([dynamic]NodeIndex, len(children)),
		type     = type,
		data     = data,
	}
	copy(node.children[:], children)

	return node
}

destroy_node :: proc(self: ^ASTNode) {
	delete(self.children)
}

parse_program :: proc(self: ^ParserContext) -> ParserStatus {
	for token_index := 0; token_index < len(self.tokens); token_index += 1 {
		if self.tokens[token_index].type == .FILEPATH {
			continue
		}

		parse_tlstmt(self, &token_index) or_return
		append(&self.tree_nodes[0].children, len(self.tree_nodes) - 1)
	}

	return .SUCCESS
}

parse_tlstmt :: proc(self: ^ParserContext, token_index: ^int) -> ParserStatus {
	current_token := &self.tokens[token_index^]

	if current_token.type != .IDENTIFIER {
		fmt.eprintfln(
			"Token at {}:{} isn't an identifier",
			current_token.line,
			current_token.column,
		)

		return .FAILURE
	}

	identifier_node := create_node(.IDENTIFIER, current_token.symbol_index)
	append(&self.tree_nodes, identifier_node)

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	if current_token.type != .COLON {
		fmt.eprintfln("Token at {}:{} isn't a COLON", current_token.line, current_token.column)

		return .FAILURE
	}

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	type_identifier := "auto"
	type_data := current_token.symbol_index
	if type_data != NO_SYMBOL_INDEX {
		type_identifier = get_symbol(self.symbols, type_data)

		token_index^ += 1
		current_token = &self.tokens[token_index^]

		if current_token.type == .SEMICOLON {
			define_node := create_node(current_token.type == .COLON ? .DEFINE_CONST : .DEFINE,
							   type_data, {len(self.tree_nodes) - 1})
			append(&self.tree_nodes, define_node)

			return .SUCCESS
		}
	} else {
		type_data = append_symbol(self.symbols, type_identifier)
	}

	define_node := create_node(current_token.type == .COLON ? .DEFINE_CONST : .DEFINE,
							   type_data, {len(self.tree_nodes) - 1})

	token_index^ += 1
	parse_expr(self, token_index) or_return

	append(&define_node.children, len(self.tree_nodes) - 1)

	if (self.tree_nodes[define_node.children[len(define_node.children) - 1]].type == .FUNCTION) {
		pop_front(&define_node.children)
	}

	append(&self.tree_nodes, define_node)

	if self.tokens[token_index^].type == .RBRACE {
		return .SUCCESS
	}

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	if current_token.type != .SEMICOLON {
		fmt.eprintfln("Missing ';' at {}:{}", current_token.line, current_token.column)

		return .FAILURE
	}

	return .SUCCESS
}

parse_stmt :: proc(self: ^ParserContext, token_index: ^int) -> ParserStatus {
	current_token := &self.tokens[token_index^]

	if current_token.type != .IDENTIFIER {
		fmt.eprintfln(
			"Token at {}:{} isn't an identifier",
			current_token.line,
			current_token.column,
		)

		return .FAILURE
	}

	identifier_node := create_node(.IDENTIFIER, current_token.symbol_index)

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	if current_token.type == .EQUAL {
		set_node := create_node(.SET, identifier_node.data)

		token_index^ += 1
		parse_expr(self, token_index) or_return

		append(&set_node.children, len(self.tree_nodes) - 1)
		append(&self.tree_nodes, set_node)

		token_index^ += 1
		current_token = &self.tokens[token_index^]

		if current_token.type != .SEMICOLON {
			fmt.eprintfln("Missing ';' at {}:{}", current_token.line, current_token.column)

			return .FAILURE
		}

		return .SUCCESS
	}

	if current_token.type != .COLON {
		fmt.eprintfln("Token at {}:{} isn't ':'", current_token.line, current_token.column)

		return .FAILURE
	}

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	type_identifier := "auto"
	type_data := current_token.symbol_index
	if type_data != NO_SYMBOL_INDEX {
		type_identifier = get_symbol(self.symbols, type_data)

		token_index^ += 1
		current_token = &self.tokens[token_index^]
	} else {
		type_data = append_symbol(self.symbols, type_identifier)
	}

	define_node := create_node(current_token.type == .COLON ? .DEFINE_CONST : .DEFINE_SET,
							   type_data, {len(self.tree_nodes)})

	append(&self.tree_nodes, identifier_node)

	token_index^ += 1
	parse_expr(self, token_index) or_return

	append(&define_node.children, len(self.tree_nodes) - 1)

	if (self.tree_nodes[define_node.children[len(define_node.children) - 1]].type == .FUNCTION) {
		pop_front(&define_node.children)
	}

	append(&self.tree_nodes, define_node)

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	if current_token.type != .SEMICOLON {
		fmt.eprintfln("Missing ';' at {}:{}", current_token.line, current_token.column)
		return .FAILURE
	}

	return .SUCCESS
}

parse_expr :: proc(self: ^ParserContext, token_index: ^int) -> ParserStatus {
	current_token := &self.tokens[token_index^]

	if current_token.type == .LPAREN {
		function_identifier := len(self.tree_nodes) - 1

		token_index^ += 1
		current_token = &self.tokens[token_index^]

		if current_token.type == .RPAREN {
			parse_func(self, token_index) or_return
			self.tree_nodes[len(self.tree_nodes) - 1].children[0] = function_identifier

			return .SUCCESS
		}

		token_index^ -= 1
	}

	is_negative := current_token.type == .MINUS

	token_index^ += current_token.type == .PLUS || is_negative ? 1 : 0
	current_token = &self.tokens[token_index^]

	expr_node := create_node(current_token.type == .IDENTIFIER ? .IDENTIFIER : .CONSTANT,
								 current_token.symbol_index)
	append(&self.tree_nodes, expr_node)

	if is_negative {
		append(&self.tree_nodes, create_node(.NEGATIVE, NO_SYMBOL_INDEX, { len(self.tree_nodes) - 1 }))
	}

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	if current_token.type == .SEMICOLON || current_token.type == .RPAREN {
		token_index^ -= 1

		return .SUCCESS
	}

	operator_node := create_node(.OPERATOR, NO_SYMBOL_INDEX, { len(self.tree_nodes) - 1 })

	operator_builder := strings.builder_make(0, 1)
	defer strings.builder_destroy(&operator_builder)

	for current_token.type != .SEMICOLON && current_token.type != .RPAREN {
		strings.write_rune(&operator_builder, get_operator_rune(current_token.type))

		token_index^ += 1
		current_token = &self.tokens[token_index^]

		if current_token.type == .LPAREN {
			token_index^ += 1

			parse_expr(self, token_index) or_return
			append(&operator_node.children, len(self.tree_nodes) - 1)
		} else {
			expr_node = create_node(current_token.type == .IDENTIFIER ? .IDENTIFIER : .CONSTANT,
										current_token.symbol_index)
			append(&self.tree_nodes, expr_node)
			append(&operator_node.children, len(self.tree_nodes) - 1)
		}

		token_index^ += 1
		current_token = &self.tokens[token_index^]
	}

	token_index^ -= int(current_token.type == .SEMICOLON)
	operator_string := strings.to_string(operator_builder)
	operator_node.data = append_symbol(self.symbols, operator_string)

	append(&self.tree_nodes, operator_node)

	return .SUCCESS
}

parse_func :: proc(self: ^ParserContext, token_index: ^int) -> ParserStatus {
	current_token := &self.tokens[token_index^]

	token_index^ += 1
	current_token = &self.tokens[token_index^]

	func_node := create_node(.FUNCTION, 0, {0})

	if current_token.type == .DIRECTIVE {
		directive_symbol := get_symbol(self.symbols, current_token.symbol_index)
		if directive_symbol != "proc" {
			fmt.eprintfln(
				"Unexpected Directive #{} at {}:{}",
				directive_symbol,
				current_token.line,
				current_token.column,
			)

			return .FAILURE
		}

		func_node.data = 1

		token_index^ += 1
		current_token = &self.tokens[token_index^]
	}

	if current_token.type != .LBRACE {
		fmt.eprintfln("Expected Codeblock, found {}", current_token)

		return .FAILURE
	}

	token_index^ += 1

	block_node := create_node(.BLOCK)

	for ; self.tokens[token_index^].type != .RBRACE; token_index^ += 1 {
		if self.tokens[token_index^].type == .FILEPATH {
			continue
		}

		parse_stmt(self, token_index) or_return
		append(&block_node.children, len(self.tree_nodes) - 1)
	}

	append(&func_node.children, len(self.tree_nodes))

	append(&self.tree_nodes, block_node)
	append(&self.tree_nodes, func_node)

	return .SUCCESS
}

get_operator_rune :: proc(type: TokenType) -> rune {
	#partial switch type {
	case .PLUS: return '+'
	case .MINUS: return '-'
	case .MUL: return '*'
	case .DIV: return '/'
	case .REM : return '%'
	case .SEMICOLON: return ';'
	}

	return ' '
}
