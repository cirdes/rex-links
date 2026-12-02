# rex-links

Open web links clicked in [Rex](https://www.superlogical.com/rex) in a floating pane inside Rex, next to where you clicked. Hold <kbd>⌥</kbd> while clicking to open the link in your regular browser instead. Links from every other app keep going to your regular browser.

macOS only.

## How it works

macOS sends every link to one default browser, so you set Rex Links.app, a tiny app, as the default. When a link comes from Rex, it leaves the URL in a file and presses <kbd>⌘⇧B</kbd> in Rex. Anything else, or a link clicked with <kbd>⌥</kbd>, goes to the browser that was the default before.

The Rex plugin (`init.lua`) binds <kbd>⌘⇧B</kbd> to an action that opens the URL in a floating pane, running [terminal-browser](https://terminal-browser.com) by default. Pressed by hand, <kbd>⌘⇧B</kbd> opens the URL on the clipboard, or closes the pane if it's open.

The app presses a key because Rex doesn't tell outside programs which session is on screen; a key press is the one thing that reaches the pane you clicked in. That's why it needs the Accessibility permission.

## Install

Requires Xcode Command Line Tools (`xcode-select --install`) and terminal-browser (`brew install terminal-browser`), or another command; see [Options](#options).

```sh
git clone https://github.com/cirdes/rex-links ~/.config/rex/rex-links
bash ~/.config/rex/rex-links/build.sh --set-default
```

macOS asks you to confirm the new default browser. Your previous browser is remembered and still gets every link that isn't for Rex.

Add to `~/.config/rex/init.lua`, then run `rex config reload`:

```lua
require("rex-links").setup{}
```

Click a link in Rex. macOS asks for the Accessibility permission: turn on **Rex Links** in **System Settings → Privacy & Security → Accessibility**. Until you do, links go to your browser.

### Signing

`build.sh` signs the app with a self-signed certificate it creates once in your login keychain ("Rex Links Local"). Signed with the same certificate, the app keeps its Accessibility permission when you rebuild it. With an ad-hoc signature, macOS would forget it on every build.

## Options

```lua
require("rex-links").setup{
  bounds = { 0.15, 0.05, 0.7, 0.9 }, -- x, y, width, height, as fractions of the tab
  label = "rex-links",               -- label of the floating pane
  command = function(url)            -- what runs in the pane
    return { "/opt/homebrew/bin/terminal-browser", "open", url }
  end,
}
```

The key is always <kbd>⌘⇧B</kbd>, since the app presses it.

The app reads its settings with `defaults`:

| Key | Default | |
| --- | --- | --- |
| `browser` | the default browser before `--set-default` (else Safari) | Bundle ID of the browser for everything else, such as `com.google.Chrome` |
| `modifier` | `option` | Key that sends a Rex link to `browser`: `option`, `shift` or `control` |

```sh
defaults write com.cirdes.rex-links browser com.google.Chrome
```

<kbd>⇧⌘</kbd>-click can't be used: Rex keeps it for Quick Look, so the link never reaches the app.

## Troubleshooting

- If Rex links go to your browser, the app has lost the Accessibility permission. Run `tccutil reset Accessibility com.cirdes.rex-links`, click a link and allow it again. Turning the switch off and on isn't enough.
- To undo, pick your browser again in **System Settings → Desktop & Dock → Default web browser**.

## License

MIT
