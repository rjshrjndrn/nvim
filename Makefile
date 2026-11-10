export NVIM_APPNAME := nvim-revamped
SPECS ?= $(wildcard tests/*_spec.lua)
RUN = lua local ok, e = pcall(dofile, vim.env.SPEC) if not ok then io.stdout:write("FAIL " .. tostring(e) .. "\n") vim.cmd("cq!") end

.PHONY: test bench update

# specs whose first line is "-- ui" need an attached UI: run them in tmux
test:
	@for f in $(SPECS); do echo "== $$f"; \
	  if head -1 $$f | grep -q '^-- ui'; then bash tests/tui.sh $$f || exit 1; \
	  else SPEC=$$f timeout 60 nvim --headless -c '$(RUN)' || exit 1; fi; done

bench:
	@nvim --headless --startuptime /tmp/nvim-revamped.startup +qa && grep "NVIM STARTED" /tmp/nvim-revamped.startup; rm -f /tmp/nvim-revamped.startup

update:
	nvim -c 'lua vim.pack.update()'
