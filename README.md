<div align="center">

<img src="docs/library.jpg" width="100%" alt="XBridge. On the left, on dark red cloth, a post about a koi pond: its picture is half real and half cross-stitch, with a needle and red thread between them, and below it what the post is good for. On the right, on linen, all saved posts as small embroideries, sorted into Keep, Look and Skip.">

# XBridge

**The good things you find on X, ready for your AI.**

Save a post in one press. Your AI gets all of it.

<a href="https://github.com/GhostOfTahiti/XBridge/releases/latest/download/XBridge.zip"><img src="docs/download.svg" width="260" alt="Download for Mac"></a>

Free and open source, for Apple silicon Macs with macOS 26 or later

[![Tests](https://github.com/GhostOfTahiti/XBridge/actions/workflows/tests.yml/badge.svg)](https://github.com/GhostOfTahiti/XBridge/actions/workflows/tests.yml)
[![Release](https://img.shields.io/github/v/release/GhostOfTahiti/XBridge?style=flat&label=release&labelColor=17070A&color=B4192F)](https://github.com/GhostOfTahiti/XBridge/releases/latest)
[![MIT licence](https://img.shields.io/badge/licence-MIT-B4192F?style=flat&labelColor=17070A)](LICENSE)

</div>

You know the routine. You find a great post. The link is in a reply, the prompt is in a screenshot, the trick is in the video. You send it to your AI, and it can't open X.

**XBridge ends it.** It reads the whole post, writes down what's in the pictures and the video, checks every project it links to, and hands all of it to ChatGPT, Claude and any AI with [MCP](https://modelcontextprotocol.io).

## You saved it once. Your AI finds it when it counts

> **You:** Build me an animation of how an engine works.
>
> **Your AI, in XBridge:** *gears for a mechanical engine animation*
>
> **XBridge:** A gear generator, an engine simulator and a physics engine, each with its link, from a post you saved last week.

You don't have to remember what you saved, or where. You say what you want, and your AI looks through everything you ever liked.

## What your AI gets

| In the post | Without XBridge | With XBridge |
|---|---|---|
| The link is in the author's own reply | Missed | Found, and put with the post |
| The prompt is in a screenshot | A picture | Written out as text |
| The trick is in the video | Skipped | What's said and what's on the screen, in words |
| It links to twenty projects | Twenty tabs | Each one checked: what it is, how alive it is |
| It shouts, but the thing is good | You decide, every time | Sorted by what's in it, with the reason in one sentence |
| You wrote "the water, not the fish" | Lost in a chat | The first thing every AI reads |

## One press, and it's yours

<table>
<tr>
<td width="37%" valign="top"><img src="docs/card.png" width="100%" alt="A small linen card for a copied link, with the post's picture, its title and a line for a few words."><br><b>Copy a link on X.</b> The card shows up, ready to save with a few words. It tells you at once if you already have the post.</td>
<td width="63%" valign="top"><img src="docs/ask.png" width="100%" alt="Ada wants to come in, from ChatGPT over the internet. The letter A is embroidered in a hoop, with a stitched fingerprint beside it. It says: Touch to allow, or Don't allow."><br><b>One touch lets an AI in.</b> It can find, read and save posts. Nothing else. No passwords, no keys, nothing to copy.</td>
</tr>
</table>

On your iPhone it's in the X app's Share button.

## Your collection, in one hoop

<img src="docs/phone-ask.jpg" alt="The same hoop with the letter A in it: Ada wants to come in, from ChatGPT over the internet. Below it, Allow with Face ID and Don't allow." width="210" align="right"><img src="docs/phone.jpg" alt="XBridge on an iPhone: a koi pond embroidered in a round wooden hoop, with its title and the words: the water, not the fish." width="210" align="right">

**Swipe,** and a needle sews the next post over this one. **Hold,** and the threads part to show the real picture.

When an AI knocks while you're out, your phone buzzes and the same hoop shows who it is. You say yes with Face ID.

It lives on your Home Screen, without the App Store.

<br clear="right">

## Works with the AI you already use

| On your Mac | In your browser |
|---|---|
| ChatGPT, Codex, Claude | ChatGPT, Claude, Grok |
| Any app that speaks MCP | Any AI that can add its own MCP server |

They all share one collection. Save with one, find with the other.

## Start in three steps

**1. [Download XBridge](https://github.com/GhostOfTahiti/XBridge/releases/latest/download/XBridge.zip)** and open it.

**2. Say yes to macOS.** Press **Done**, then go to **System Settings**, **Privacy & Security**, and press **Open Anyway**. You do this once.

**3. Save your first post.** Copy its link on X and press **Save**.

Then open **Setup** to let your AI in, and to add a free Google key if you want posts sorted for you. [The guide](docs/guide.md) has every step.

## Yours alone

No X account. No tracking. Nothing is sent to the maker of XBridge. Your posts are plain files in a folder you choose, and the few words you write about them are never sent to Google. [How XBridge keeps you safe](SECURITY.md).

## Questions

<details>
<summary><b>Is it really free?</b></summary>
<br>
Yes. The sorting uses your own free key from Google, and everything else works without one.
</details>

<details>
<summary><b>Do I need an X account?</b></summary>
<br>
No. XBridge reads public posts through <a href="https://github.com/FxEmbed/FxEmbed">FxEmbed</a>, a free service. Private accounts and deleted posts can't be read.
</details>

<details>
<summary><b>What if I don't agree with the sorting?</b></summary>
<br>
You win. Move a post, or write a few words about it, and that decides. Skipped posts stay in the list, and nothing is ever deleted.
</details>

<details>
<summary><b>Can an AI mess up my collection?</b></summary>
<br>
It can add posts and read them. It can't move, change or delete any.
</details>

## Join in

Ideas, bug reports and code are welcome: [CONTRIBUTING.md](CONTRIBUTING.md). If XBridge saves you a few tabs, give it a star so others find it.

## Credits

- Posts come through [FxEmbed](https://github.com/FxEmbed/FxEmbed).
- The shine of the thread was inspired by the textile studies in [gokayfem/glsl-studies](https://github.com/gokayfem/glsl-studies) (MIT).
- Type: Gloock and Hanken Grotesk (SIL Open Font License, in `Resources/Fonts`).
- Logo, icon, thread and demo pictures: made for XBridge.

XBridge has nothing to do with X Corp. MIT licence, see [LICENSE](LICENSE).
