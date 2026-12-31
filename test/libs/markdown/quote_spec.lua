local t = require("test.testutil")
local m = require("test.libs.markdown.helper")

t.describe("markdown quotes and callouts", function()
	t.before_each(function()
		m.clear(30, 14)
	end)

	t.it("draws one bar per level", function()
		m.open({ "> one", "> two", ">", "> > inner", "> ### Head", "" })
		t.eq({ "│ one", "│ two", "│", "│ │ inner", "│ 󰼑  Head" }, m.rows())
	end)

	t.it("keeps the bars on wrapped rows, between words", function()
		m.open({ "> a long quoted line that has to wrap onto rows", "> > and a nested one that wraps as well here", "" })
		t.eq({
			"│ a long quoted line that has",
			"│ to wrap onto rows",
			"│ │ and a nested one that",
			"│ │ wraps as well here",
		}, m.rows())
	end)

	t.it("titles the five GitHub callouts", function()
		m.open({ "> [!NOTE]", "> Restart.", "", "> [!TIP]", "> x", "", "> [!IMPORTANT]", "", "> [!WARNING]", "", "> [!CAUTION]", "", "> [!OTHER]" })
		t.eq({
			"│ ● Note",
			"│ Restart.",
			"",
			"│ ✦ Tip",
			"│ x",
			"",
			"│ ◆ Important",
			"",
			"│ ▲ Warning",
			"",
			"│ ■ Caution",
			"",
			"│ [!OTHER]",
		}, m.rows())
	end)
end)
