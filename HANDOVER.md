# How XBridge is built

One Swift package, no outside packages. One program is the menu bar app, the helper for AI agents and the Terminal command.

| Where | What it does |
|---|---|
| `Sources/Core/Reader.swift` | Fetches a post with its thread, quote and replies. The only file that knows where posts come from |
| `Sources/Core/Post.swift` | What a post is, links, and hidden characters made visible |
| `Sources/Core/Eyes.swift` | Words in pictures (Vision), short name and sentence (Apple's model), GitHub facts |
| `Sources/Core/Judge.swift` | The questions for Google's judge, its limits, and the cut-offs |
| `Sources/Core/Card.swift` | A saved post, the pile it's in, and the page agents read. `Taste` reads the owner's words |
| `Sources/Core/Library.swift` | Settings, files on disk, search, and the queue that reads and judges |
| `Sources/Core/Agents.swift` | The three tools for agents |
| `Sources/Core/Guests.swift` | Who may come in: agents, web connections, phones, and the requests that wait for a yes |
| `Sources/Core/Door.swift`, `Identity.swift` | How an agent on this Mac gets in, and which app is really behind it |
| `Sources/Core/Outside.swift`, `Phone.swift`, `Shortcut.swift` | The line to the owner's address, a yes from the iPhone, and the Share button |
| `Sources/Core/Keys.swift` | `Proof`: this Mac proves itself to the address. `Vault`: the Google key, locked by the security chip |
| `Sources/Core/Ears.swift` | What's said and shown in a video, as words |
| `Sources/Core/Together.swift` | Posts about the same thing become one card |
| `Sources/XBridge/` | The app. `Ask.swift` is the Touch ID window, `Loom.swift` the live thread, `Stitch.swift` every drawn one, `Parts.swift` colours and type |
| `relay/` | The address: a Cloudflare Worker with one Durable Object. Web agents, the iPhone page and the letterbox |
| `docs/demo/` | Made-up posts and the scenes for their pictures, for `XBridge demo` |

## How a save travels

1. A link comes in from the copied-link card, the iPhone or an agent. It's written to disk at once.
2. The post is fetched with everything around it. Code checks the facts: does the project exist, what licence, how fresh.
3. The judge gets the public post and a fixed list of questions, and answers with numbers.
4. The pile is decided in this order: the owner moved it by hand, his words, the judge.
5. `post.md`, `post.json` and `INDEX.md` are written.

New saves always go before old posts that are being brought in.

## Working on it

```sh
scripts/build.sh           # build
scripts/build.sh test      # tests, then build
scripts/build.sh install   # build, put it in /Applications, open it
WRANGLER=<path> node --test relay/test.mjs
```

`scripts/dev.sh` stays open in the owner's Terminal, so an agent can build, test, install and take pictures without asking each time. Its words are at the top of the file. Machine-specific paths go in `.local.env`, which Git ignores.

The cut-offs `Judge.keep` and `Judge.skip` belong to exactly this list of questions. The numbers shift when a question changes, so check them again on real posts.

## Learned the hard way

- Never put a secret in the login keychain. It ties an item to one exact build, so macOS asks for the password after every update. `Vault` doesn't, and a test makes sure nobody brings it back.
- An install or a picture must never show a window or take the keyboard. `build.sh install` opens XBridge quietly, and `XBridge demo <page> <file>` draws its picture without appearing on the screen.
- A quoted post comes back without its Article, so it's fetched once more by itself.
- Listing what a person posted failed for 4 of 5 accounts when it was tried. Don't build on it.
- `NSString` path functions turn `https://` into `https:/`. Never use them on links.
- Reading text with automatic language turned quote marks into Vietnamese letters. English posts are read as English.
- Google's judge can miss the last line of a long text, so the text ends with `END OF DOCUMENT`.
- In a shortcut, **Get URLs from Input** only takes the shared thing as a `WFTextTokenString` with a placeholder. As a plain attachment the step stays empty, and the iPhone sends no link.
- macOS file names ignore capitals: `tests` and `Tests` are the same folder.
