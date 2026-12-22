# Helping with XBridge

Thanks for looking. Small, clear changes are the easiest to accept.

## Something doesn't work
Open an issue with your macOS version, what you did and what happened. If a post isn't read well, add its link. Leave out anything you want to keep private.

A way to get in without the owner's yes is different. Please report it privately, see [SECURITY.md](SECURITY.md).

## Changing the code
1. Run `scripts/build.sh test` before you start, so you know it works on your Mac.
2. Make one change. No outside packages, and nothing personal in the code.
3. If you touch `Guests`, `Door`, `Identity`, `Outside`, `Phone`, `Keys` or `relay`, add a test that tries to break it.
4. If people can see the change, add a picture from before and after. `XBridge demo <page> <file.png>` draws one with made-up posts, without opening a window.
5. Open a pull request and say what it does for the person using XBridge.

[AGENTS.md](AGENTS.md) holds the short list of rules the code follows.
