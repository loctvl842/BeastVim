(identifier) @variable

(property_identifier) @variable.member

(function_declaration
  name: (identifier) @function @type)

(required_parameter
  pattern: (identifier) @variable.parameter)

(type_identifier) @type

(predefined_type) @type.builtin

"export" @keyword.import

"function" @keyword.function

(string) @string

[
  "("
  ")"
  "{"
  "}"
] @punctuation.bracket

":" @punctuation.delimiter

"=" @operator

(jsx_opening_element
  [
    "<"
    ">"
  ] @tag.delimiter @operator)

(jsx_opening_element
  name: (identifier) @_element @tag.builtin
  (#lua-match? @_element "^[a-z]"))

(jsx_attribute
  (property_identifier) @tag.attribute)

; Runs over several lines.
(jsx_element
  (jsx_text) @none @spell)
