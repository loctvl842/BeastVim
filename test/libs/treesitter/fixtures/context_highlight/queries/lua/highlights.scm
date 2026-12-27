; Test queries for context_highlight_spec.lua: small on purpose, so the spec does not change with
; Neovim's bundled queries or with the ones the config downloads.
(identifier) @variable

(dot_index_expression
  field: (identifier) @variable.member)

(function_declaration
  name: (dot_index_expression
    field: (identifier) @function))

(parameters
  (identifier) @variable.parameter)

[
  "function"
] @keyword.function

[
  "if"
  "then"
] @keyword.conditional

[
  "."
  ","
] @punctuation.delimiter

[
  "("
  ")"
] @punctuation.bracket

"~=" @operator

(nil) @constant.builtin

(comment) @comment @spell

; A priority of its own, and a helper capture that is never drawn.
((identifier) @_name @module
  (#eq? @_name "M")
  (#set! priority 125))
