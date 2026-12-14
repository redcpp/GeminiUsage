.PHONY: build universal install run test assets audit release clean

build:
	@zsh ./Scripts/build_app.sh

universal:
	@zsh ./Scripts/build_app.sh --universal

install:
	@zsh ./Scripts/build_app.sh --install

run: build
	@open "./dist/Gemini Usage.app"

test: build
	@"./dist/Gemini Usage.app/Contents/MacOS/GeminiUsage" --smoke-test

assets: build
	@mkdir -p "./docs/assets"
	@"./dist/Gemini Usage.app/Contents/MacOS/GeminiUsage" --render-readme-assets "./docs/assets"
	@TMP_ICON_DIR="$$(mktemp -d)" && \
		swiftc -O -module-cache-path "$${TMPDIR:-/tmp}/gemini-usage-module-cache" ./Scripts/generate_icon.swift -o "$$TMP_ICON_DIR/gen" && \
		"$$TMP_ICON_DIR/gen" "$$TMP_ICON_DIR/iconset" && \
		cp "$$TMP_ICON_DIR/iconset/icon_256x256@2x.png" "./docs/assets/app-icon.png" && \
		rm -rf "$$TMP_ICON_DIR"

audit:
	@zsh ./Scripts/audit_privacy.sh

release:
	@zsh ./Scripts/package_release.sh

clean:
	@rm -rf ./dist ./.build
