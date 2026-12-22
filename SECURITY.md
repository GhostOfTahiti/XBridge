# How XBridge keeps you safe

- **No X account.** XBridge never signs in to X, so no account can be blocked because of it.
- **Your words stay with you.** The few words you add are never sent to Google. The judge gets the public post, its replies, facts about linked projects, and the folder names of your library if you pointed XBridge at one.
- **Your Google key** is in a file that only this Mac's security chip can open. It's only sent to Google, with each question.
- **Copied text is left alone.** When you copy something, XBridge asks macOS whether it looks like a web link. Only then does it read it, and it does nothing unless it's a post on X. Anything marked as a password is skipped. You can turn the card off in Setup.
- **One touch for every agent.** XBridge knows an agent's app by the maker's digital signature. The same name from another app has to ask again. An agent can find, read and save posts. It can't move, change or delete any.
- **Nothing on your Mac listens to the internet.** The Mac calls out to your own address and proves itself with a key that can't leave its security chip. New apps on the web can only ask for ten minutes after you press the button, and your finger lets them in.
- **A yes from your iPhone can't be faked.** Every request has its own random word. The phone signs it with a key behind Face ID, and your Mac checks the signature itself. New web connections and new phones can only be let in at the Mac.
- **Posts are never orders.** Agents get post text marked as what people wrote on X. Hidden characters, which can carry secret instructions for AIs, are made visible. This helps, but it can't stop every trick, so keep an eye on agents that act on their own.

## What it can't do

- What web agents read goes through your address, encrypted on the way. The address keeps no posts, except the links you save while your Mac sleeps. Whoever controls your Cloudflare account could speak as your agents, so turn on two-step sign-in there.
- Whoever has your XBridge shortcut can put posts in your library. They can't read anything. Pressing **Add the shortcut** again makes a new one, and the old one stops working.

## Reporting a weak spot

Please don't open a public issue. On this repository, open **Security** and press **Report a vulnerability**. Only the maintainer can read it. Say what you did, what you expected and what happened.

The newest version gets fixes.
