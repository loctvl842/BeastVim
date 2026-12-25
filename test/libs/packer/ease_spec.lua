local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- ease.step is the whole timing of the install page: a fraction of the remaining distance, at least half a percent.
t.describe("packer ease", function()
	t.before_each(h.clear)

	local function run(shown, target, smoothing, ticks)
		return n.exec_lua(function(s, tg, sm, k)
			local ease = require("beast.libs.packer.ease")
			local out = {}
			for _ = 1, k do
				s = ease.step(s, tg, sm)
				table.insert(out, s)
			end
			return out
		end, shown, target, smoothing, ticks)
	end

	t.it("from 25 toward 72 at 0.25 shows 52 after 3 ticks and arrives within 20", function()
		local seq = run(25, 72, 0.25, 20)
		t.eq(52, math.floor(seq[3] + 0.5))
		t.eq(72, seq[20])
	end)

	t.it("never passes the target and never moves backwards while it rises", function()
		local seq = run(0, 100, 0.25, 60)
		local prev, ok = 0, true
		for _, v in ipairs(seq) do
			if v < prev or v > 100 then
				ok = false
			end
			prev = v
		end
		t.eq(true, ok)
		t.eq(100, seq[#seq])
	end)

	t.it("smoothing 1.0 snaps to the target in one step", function()
		t.eq({ 90 }, run(10, 90, 1.0, 1))
	end)

	t.it("a gap smaller than the floor moves half a percent and arrives", function()
		t.eq({ 10.5, 11 }, run(10, 11, 0.05, 2))
		t.eq({ 10.2 }, run(10, 10.2, 0.05, 1))
	end)

	t.it("the floor wins over a small fraction", function()
		-- gap 10 at 0.05 is 0.5, gap 4 at 0.05 is 0.2: the floor of 0.5 applies
		t.eq({ 4.5 }, run(4, 8, 0.05, 1))
	end)

	t.it("a lower target snaps to it", function()
		t.eq({ 30 }, run(60, 30, 0.25, 1))
	end)
end)
