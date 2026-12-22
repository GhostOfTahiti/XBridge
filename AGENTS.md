# For agents working on XBridge

- Read `README.md` for what it is and `HANDOVER.md` for how it's built.
- One question decides every feature: does it help an agent use a post, or help the owner save one with less effort? If neither, leave it out.
- Plain words everywhere the owner looks. No outside packages.
- Nothing personal in the code: no names, folders, keys or addresses. Everything is filled in in Setup.
- The owner's words and private files never go to Google.
- Builds go to `$XBRIDGE_BUILD`, never in the source.
- Run the tests, then look at it with `XBridge demo <page> <file.png>`. Never open windows on the owner's screen while testing.
- Commit under the owner's Git name, without an AI name. Push or publish only when he says so.
