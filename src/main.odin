package main

import "core:os"
import "core:io"
import "core:fmt"
import "core:mem"
import "core:time"

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	cmd_args := os.args

	file_path: string

	if len(cmd_args) < 2 {
		// fmt.println("Usage: dignity <file path>")
		// return
		file_path = "examples\\hello.dig"
	} else {
		file_path = cmd_args[1]
	}

	tokenizer_context := create_tokenizer_context()
	defer destroy_tokenizer_context(&tokenizer_context)

	start := time.now()
	total_time: time.Duration

	tokenizer_context.open_file = file_path
	tokenizer_status := tokenize(&tokenizer_context)
	if tokenizer_status != .SUCCESS {
		fmt.eprintfln("{}\n", tokenizer_context.symbols[:])
		fmt.eprintln(tokenizer_context.tokens[:])

		in_stream := os.to_stream(os.stdin)

		// Read until newline character
		for {
			ch, sz, err := io.read_rune(in_stream)
			if err != nil {
				break
			}
			if ch == '\n' {
				break
			}
		}
		
		return
	}

	fmt.printfln("\nTokenization: {}", time.since(start))
	total_time = time.since(start)

	parser_context := create_parser_context(&tokenizer_context)
	defer destroy_parser_context(&parser_context)

	start = time.now()

	parser_status := parse_program(&parser_context)
	if parser_status != .SUCCESS {
		fmt.eprintfln("{}\n\n{}\n", parser_context.symbols^, parser_context.tokens^)
		fmt.eprintln(parser_context.tree_nodes[:])
		return
	}

	fmt.printfln("Parsing: {}", time.since(start))
	total_time += time.since(start)

	type_context := create_type_context(&parser_context)
	defer destroy_type_context(&type_context)

	start = time.now()

	type_check_status := type_check_tree(&type_context)
	if type_check_status != .SUCCESS {
		fmt.eprintfln("{}\n\n{}\n", parser_context.symbols^, parser_context.tokens^)
		fmt.eprintln(parser_context.tree_nodes[:])
	}

	fmt.printfln("Type Checking: {}", time.since(start))
	total_time += time.since(start)

	ir_generator_context := create_ir_generator_context(&parser_context)
	defer destroy_ir_generator_context(&ir_generator_context)

	start = time.now()

	ir_generator_status := create_ir_from_ast(&ir_generator_context)
	if ir_generator_status != .SUCCESS {
		fmt.eprintfln("{}\n", ir_generator_context.symbols^)
		for node in ir_generator_context.tree_nodes^ {
			fmt.eprintln(node)
		}
		fmt.eprintfln("\n{}", ir_generator_context.instructions[:])
		return
	}

	fmt.printfln("IR Generation: {}", time.since(start))
	total_time += time.since(start)

	start = time.now()

	generated_json := create_json_from_ir(&ir_generator_context)

	fmt.printfln("JSON Creation: {}", time.since(start))
	total_time += time.since(start)

	fmt.printfln("Total: {}\n", total_time)

	fmt.println(generated_json)
}
