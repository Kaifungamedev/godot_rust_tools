## Syntax highlighter for Rust source files. Uses the colors of the editor's text editor theme.
@tool
class_name RustToolsSyntaxHighlighter
extends EditorSyntaxHighlighter

const _COLOR_SETTING_PREFIX := "text_editor/theme/highlighting/"

const _KEYWORDS: Array[String] = [
	"as", "async", "const", "crate", "dyn", "enum", "extern", "false", "fn", "impl", "in", "let",
	"mod", "move", "mut", "pub", "ref", "self", "Self", "static", "struct", "super", "trait", "true",
	"type", "unsafe", "use", "where",
]

const _CONTROL_FLOW_KEYWORDS: Array[String] = [
	"await", "break", "continue", "else", "for", "if", "loop", "match", "return", "while",
]

const _PRIMITIVE_TYPES: Array[String] = [
	"bool", "char", "str",
	"i8", "i16", "i32", "i64", "i128", "isize",
	"u8", "u16", "u32", "u64", "u128", "usize",
	"f16", "f32", "f64", "f128",
]

## Godot's builtin (i.e. non-class) types, as they are named in godot-rust.
const _GODOT_BUILTIN_TYPES: Array[String] = [
	"Aabb", "Array", "Basis", "Callable", "Color", "Dictionary", "GString", "Gd", "NodePath",
	"PackedArray", "PackedByteArray", "PackedColorArray", "PackedFloat32Array", "PackedFloat64Array",
	"PackedInt32Array", "PackedInt64Array", "PackedStringArray", "PackedVector2Array",
	"PackedVector3Array", "PackedVector4Array", "Plane", "Projection", "Quaternion", "Rect2",
	"Rect2i", "Rid", "Signal", "StringName", "Transform2D", "Transform3D", "VarArray",
	"VarDictionary", "Variant", "Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i",
]

## Matches the next token. Each alternative is a named group, and the first one that matches wins.
## Strings and block comments can span multiple lines, so only their opening delimiter is matched.
const _TOKEN_PATTERN := (
	r"(?<doc_comment>//(?:/(?!/)|!).*)"
	+ r"|(?<comment>//.*)"
	+ r"|(?<doc_block_comment>/\*(?:\*(?![*/])|!))"
	+ r"|(?<block_comment>/\*)"
	+ r"|(?<raw_string>\b[bc]?r(?<hashes>#*)\")"
	+ r"|(?<string>(?:\b[bc])?\")"
	+ r"|(?<char>(?:\bb)?'(?:[^\\']|\\(?:x[0-9a-fA-F]{2}|u\{[^}]*\}|.))')"
	+ r"|(?<lifetime>'[^\W\d]\w*)"
	+ r"|(?<attribute>#!?\[[\w:]*)"
	+ r"|(?<number>\b(?:0x[0-9a-fA-F_]+|0o[0-7_]+|0b[01_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?[\d_]+)?)(?:[iu](?:8|16|32|64|128|size)|f(?:16|32|64|128))?\b)"
	+ r"|(?<macro>\b[^\W\d]\w*!(?!=))"
	+ r"|(?<function>\b(?:r#)?[^\W\d]\w*(?=\s*\(|::<))"
	+ r"|(?<identifier>\b(?:r#)?[^\W\d]\w*)"
	+ r"|(?<symbol>[^\w\s])"
)

enum _Mode {
	CODE,
	BLOCK_COMMENT,
	DOC_BLOCK_COMMENT,
	STRING,
	RAW_STRING,
}

## What the highlighter is in the middle of at a line boundary.
class LineState:
	var mode: _Mode
	## Nesting level for block comments, number of `#` characters for raw strings, otherwise unused.
	var depth: int

	func _init(p_mode: _Mode, p_depth: int = 0) -> void:
		mode = p_mode
		depth = p_depth

var _token_regex := RegEx.create_from_string(_TOKEN_PATTERN)
var _string_end_regex := RegEx.create_from_string(r"\G(?:[^\"\\]|\\.)*+\"")
var _block_comment_delimiter_regex := RegEx.create_from_string(r"/\*|\*/")

## State at the end of each line, for all lines from the start of the file that were scanned so far.
var _line_end_states: Array[LineState] = []

## Maps words with a fixed meaning (keywords, builtin types) to their color.
var _word_colors: Dictionary[String, Color] = {}
## Lowercase names of all engine classes. Lowercase because godot-rust changes the capitalization
## of some of them, for example `HTTPRequest` becomes `HttpRequest`.
var _engine_classes: Dictionary[String, bool] = {}

var _text_color: Color
var _symbol_color: Color
var _engine_type_color: Color
var _user_type_color: Color
var _lifetime_color: Color
var _comment_color: Color
var _doc_comment_color: Color
var _string_color: Color
var _number_color: Color
var _function_color: Color
var _function_definition_color: Color
var _macro_color: Color
var _member_variable_color: Color
var _attribute_color: Color

func _get_name() -> String:
	return "Rust"

func _get_supported_languages() -> PackedStringArray:
	return ["rs"]

func _update_cache() -> void:
	_update_colors()
	_update_engine_classes()

	var text_edit := get_text_edit()
	if not text_edit.lines_edited_from.is_connected(_on_lines_edited_from):
		text_edit.lines_edited_from.connect(_on_lines_edited_from)

func _clear_highlighting_cache() -> void:
	_line_end_states.clear()

func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var highlighting := {}
	_highlight_line(get_text_edit().get_line(line), _get_line_start_state(line), highlighting)
	return highlighting

func _update_colors() -> void:
	_text_color = _get_color("text_color")
	_symbol_color = _get_color("symbol_color")
	_engine_type_color = _get_color("engine_type_color")
	_user_type_color = _get_color("user_type_color")
	_lifetime_color = _get_color("base_type_color")
	_comment_color = _get_color("comment_color")
	_doc_comment_color = _get_color("doc_comment_color")
	_string_color = _get_color("string_color")
	_number_color = _get_color("number_color")
	_function_color = _get_color("function_color")
	_function_definition_color = _get_color("gdscript/function_definition_color")
	_macro_color = _get_color("gdscript/global_function_color")
	_member_variable_color = _get_color("member_variable_color")
	_attribute_color = _get_color("gdscript/annotation_color")

	_word_colors.clear()
	_add_word_colors(_KEYWORDS, _get_color("keyword_color"))
	_add_word_colors(_CONTROL_FLOW_KEYWORDS, _get_color("control_flow_keyword_color"))
	_add_word_colors(_PRIMITIVE_TYPES, _get_color("base_type_color"))
	_add_word_colors(_GODOT_BUILTIN_TYPES, _engine_type_color)

func _add_word_colors(words: Array[String], color: Color) -> void:
	for word in words:
		_word_colors[word] = color

func _update_engine_classes() -> void:
	_engine_classes.clear()
	for name in ClassDB.get_class_list():
		# Classes from GDExtensions are the user's own types.
		var api_type := ClassDB.class_get_api_type(name)
		if api_type != ClassDB.API_CORE and api_type != ClassDB.API_EDITOR:
			continue
		_engine_classes[name.to_lower()] = true
		# The trait containing the virtual functions of the class, for example `INode2D`.
		_engine_classes["i" + name.to_lower()] = true

static func _get_color(name: String) -> Color:
	return EditorInterface.get_editor_settings().get_setting(_COLOR_SETTING_PREFIX + name)

## Returns the state at the start of the given line, scanning any preceding lines if needed.
func _get_line_start_state(line: int) -> LineState:
	var text_edit := get_text_edit()
	var state := LineState.new(_Mode.CODE)
	if line > 0 and not _line_end_states.is_empty():
		state = _line_end_states[mini(line, _line_end_states.size()) - 1]

	for i in range(_line_end_states.size(), line):
		var text := text_edit.get_line(i)
		# Skip tokenizing the line if it can't contain anything that continues on the next line.
		if state.mode != _Mode.CODE or text.contains("\"") or text.contains("/*"):
			state = _highlight_line(text, state, {})
		_line_end_states.append(state)

	return state

## Adds the colors for a single line to `highlighting`. Returns the state at the end of the line.
func _highlight_line(text: String, state: LineState, highlighting: Dictionary) -> LineState:
	var column := 0
	var previous_token := ""

	while column < text.length():
		if state.mode != _Mode.CODE:
			if column == 0:
				_set_color(highlighting, column, _get_mode_color(state.mode))
			match state.mode:
				_Mode.STRING:
					var string_end := _string_end_regex.search(text, column)
					if not string_end:
						return state
					column = string_end.get_end()
					state = LineState.new(_Mode.CODE)
				_Mode.RAW_STRING:
					var delimiter := "\"" + "#".repeat(state.depth)
					var delimiter_start := text.find(delimiter, column)
					if delimiter_start == -1:
						return state
					column = delimiter_start + delimiter.length()
					state = LineState.new(_Mode.CODE)
				_:
					# Block comments can be nested.
					var delimiter := _block_comment_delimiter_regex.search(text, column)
					if not delimiter:
						return state
					column = delimiter.get_end()
					var depth := state.depth + (1 if delimiter.get_string() == "/*" else -1)
					state = LineState.new(state.mode if depth > 0 else _Mode.CODE, depth)
			previous_token = ""
			continue

		var token := _token_regex.search(text, column)
		if not token:
			break

		var token_text := token.get_string()
		var start := token.get_start()
		column = token.get_end()

		var color := _symbol_color
		if token.names.has("doc_comment"):
			color = _doc_comment_color
		elif token.names.has("comment"):
			color = _comment_color
		elif token.names.has("doc_block_comment"):
			state = LineState.new(_Mode.DOC_BLOCK_COMMENT, 1)
			color = _get_mode_color(state.mode)
		elif token.names.has("block_comment"):
			state = LineState.new(_Mode.BLOCK_COMMENT, 1)
			color = _get_mode_color(state.mode)
		elif token.names.has("raw_string"):
			state = LineState.new(_Mode.RAW_STRING, token.get_string("hashes").length())
			color = _get_mode_color(state.mode)
		elif token.names.has("string"):
			state = LineState.new(_Mode.STRING)
			color = _get_mode_color(state.mode)
		elif token.names.has("char"):
			color = _string_color
		elif token.names.has("lifetime"):
			color = _lifetime_color
		elif token.names.has("attribute"):
			color = _attribute_color
		elif token.names.has("number"):
			color = _number_color
		elif token.names.has("macro"):
			color = _macro_color
		elif token.names.has("function") or token.names.has("identifier"):
			color = _get_identifier_color(token_text, previous_token, token.names.has("function"))

		_set_color(highlighting, start, color)
		# Tell the range operator apart from member access.
		previous_token = ".." if token_text == "." and previous_token == "." else token_text

	return state

func _get_mode_color(mode: _Mode) -> Color:
	match mode:
		_Mode.BLOCK_COMMENT:
			return _comment_color
		_Mode.DOC_BLOCK_COMMENT:
			return _doc_comment_color
		_Mode.STRING, _Mode.RAW_STRING:
			return _string_color
		_:
			return _text_color

func _get_identifier_color(identifier: String, previous_token: String, is_call: bool) -> Color:
	if previous_token == "fn":
		return _function_definition_color
	# After a dot, `await` is the only word with a special meaning.
	if previous_token == "." and identifier != "await":
		return _function_color if is_call else _member_variable_color
	if _word_colors.has(identifier):
		return _word_colors[identifier]
	if _is_type_name(identifier):
		return _engine_type_color if _engine_classes.has(identifier.to_lower()) else _user_type_color
	return _function_color if is_call else _text_color

## Types and enum variants are in `PascalCase`, or a single letter in the case of most generics.
## Constants are in `SCREAMING_CASE`, so they always contain at least two uppercase characters.
static func _is_type_name(identifier: String) -> bool:
	var first := identifier[0]
	if first == first.to_lower():
		return false
	return identifier.length() == 1 or identifier != identifier.to_upper()

static func _set_color(highlighting: Dictionary, column: int, color: Color) -> void:
	highlighting[column] = {"color": color}

func _on_lines_edited_from(from_line: int, to_line: int) -> void:
	var first_line := mini(from_line, to_line)
	if first_line < _line_end_states.size():
		_line_end_states.resize(first_line)
