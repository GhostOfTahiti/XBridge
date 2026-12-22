# The XBridge guide

[Install](#install) &nbsp;·&nbsp; [Let your AI in](#let-your-ai-in) &nbsp;·&nbsp; [Have posts sorted](#have-posts-sorted) &nbsp;·&nbsp; [Your own address](#your-own-address) &nbsp;·&nbsp; [How it works](#how-it-works) &nbsp;·&nbsp; [Good to know](#good-to-know) &nbsp;·&nbsp; [Build it yourself](#build-it-yourself)

## Install

You need an Apple silicon Mac with macOS 26 or later.

1. Download [XBridge.zip](https://github.com/GhostOfTahiti/XBridge/releases/latest/download/XBridge.zip). Safari unpacks it by itself. In other browsers, open the zip.
2. Open XBridge. macOS says it can't check the app. Press **Done**, not the blue **Move to Trash**.
3. Open **System Settings**, **Privacy & Security**, and scroll down to **Security**. Press **Open Anyway** next to XBridge, and confirm. You see this because XBridge isn't registered with Apple, which costs $99 a year. [Apple explains the warning here](https://support.apple.com/102445).
4. XBridge offers to move itself into Applications. Press **Move**.

It lives in the menu bar. Copy a post's link on X, and the card shows up.

**Your posts** are kept in `~/XBridge`, or in any folder you choose in **Setup**. Every post has its own folder with `post.md` to read and `post.json` for programs, and `INDEX.md` lists them all.

**Updating.** Download the new version and open it. It offers to replace the old one and keeps your posts and settings.

**Removing it.** Press **Quit XBridge** in Setup, move it from Applications to the Trash, and take the `xbridge` entry out of your AI apps' MCP settings. Its own data is in `~/Library/Application Support/XBridge Library`.

## Let your AI in

**An app on your Mac.** In **Setup**, under **Agents on this Mac**, type a name for your AI and press the app it lives in: Codex, Claude, Claude Code or Antigravity. Quit that app, open it again, and ask it to use XBridge. The first time it knocks, you touch the sensor.

**Another app that speaks MCP.** Use this in its MCP settings:

```
/Applications/XBridge.app/Contents/MacOS/XBridge connect <your AI's name>
```

**What to say to it**

- "Find what I saved about water shaders."
- "Read this with XBridge: `<link>`." The post doesn't have to be saved.
- "Save this with XBridge, my words: use these lights for the racing game."

It has three tools: `find`, `read` and `save`. It can't move, change or delete a post.

## Have posts sorted

In **Setup**, press **Get a free key** and paste it. Google's judge then sorts every post into **Keep**, **Look** or **Skip** and says why in one sentence. It judges what's in the post, not how loud it is.

- Your own words win. Move a post, or write something about it, and that decides.
- On Google's free plan, Google may use what it's sent to improve its products. So XBridge only sends public posts, never your words.
- If you keep a library of your own, point XBridge at it, and the judge says which of its folders a post belongs in.

## Your own address

For AI in your browser and for your iPhone, your Mac needs an address on the internet. You set it up once, it's free, and it's yours.

**You need** a domain on a free [Cloudflare](https://www.cloudflare.com) account, and [Node.js](https://nodejs.org) on your Mac.

**1. Put it online.** It opens Cloudflare in your browser to sign in, and signs out again when it's done.

```sh
git clone https://github.com/GhostOfTahiti/XBridge && cd XBridge
scripts/address.sh xbridge.example.com
```

**2. Tell XBridge.** Open **Setup**, type the address and press **Use it**.

### AI in your browser

1. Press **Connect a web agent** and touch the sensor. For ten minutes, and only then, one new app may ask.
2. In your AI, add a custom MCP server with the link from Setup. In ChatGPT it's under [Plugins](https://chatgpt.com/plugins), in Claude under [Connectors](https://support.claude.com/en/articles/11175166), in Grok under [Connectors](https://grok.com/connectors), **New Connector**, **Custom**. If it asks how to sign in, choose OAuth. There's an [icon](../relay/icon.png) if it wants one.
3. The page and your Mac show the same number. Touch the sensor.

### Your iPhone

**The collection.** Press **Add your iPhone** in Setup and point its camera at the square. The page tells you each step: put XBridge on your Home Screen, open it there, allow notifications, set up Face ID, and touch the sensor on your Mac.

**Saying yes.** When a new AI knocks and nobody answers at the Mac, your iPhone buzzes. Open it, see who it is, and press **Allow with Face ID**. The key stays in your phone and your Mac checks every yes, so the address in between can't fake one.

**Saving.** Press **Add the shortcut** in Setup. iCloud brings it to your iPhone, and XBridge is in the X app's Share button. If your Mac is asleep, posts wait at your address.

It needs iOS 16.4 or newer.

## How it works

```mermaid
flowchart LR
    C["You copy a link,<br/>or press Share"] --> X{{"XBridge"}}
    X -- "reads" --> P["Post, thread, replies,<br/>pictures, video"]
    X -- "checks" --> G["Every linked project"]
    X -- "asks" --> J["Google's judge"]
    P --> F[("A folder<br/>on your Mac")]
    G --> F
    J --> F
    F -- "find, read" --> A["Your AI"]
    A -- "save" --> X
    classDef dark fill:#17070A,stroke:#B4192F,color:#F6ECDD
    classDef red fill:#B4192F,stroke:#FFB9B0,color:#FFF6EE
    classDef linen fill:#E6DBC7,stroke:#B3786F,color:#2A1512
    class C,A linen
    class X red
    class P,G,J,F dark
```

- **Words in pictures** are read by Apple's Vision, **speech in videos** by Apple's speech model. Both run on your Mac.
- **Posts about the same thing** become one card: when they share a project or a page, or one quotes the other.
- **An AI is known** by the digital signature of its app, so nobody else can use its name.

## Good to know

- ChatGPT, Codex and Claude on the Mac have worked through it. So have AI in the browser and a yes with Face ID on an iPhone. Claude Code and Antigravity have their own button but haven't been tried for real yet. If you try one, please say how it went.
- XBridge reads X through [FxEmbed](https://github.com/FxEmbed/FxEmbed), a free service that isn't part of X. It could change or stop.
- GitHub answers 60 questions an hour without an account. If you save many long lists at once, some projects are checked later.
- The short name and sentence of each post are written by a model on your Mac. It can get things wrong, so the full post is always right below.
- For videos, the first half hour is listened to.

## Build it yourself

You need Apple's developer tools (`xcode-select --install`).

```sh
git clone https://github.com/GhostOfTahiti/XBridge && cd XBridge
scripts/signing.sh         # once: a private signature, so macOS remembers your permissions
scripts/build.sh install   # builds the app and puts it in the menu bar
```

`scripts/build.sh test` runs the tests, which include break-in attempts on agents, phones and the address. It's Swift, with no outside packages. The address is one JavaScript file and one page, because that's what Cloudflare runs. How it's put together is in [HANDOVER.md](../HANDOVER.md).
