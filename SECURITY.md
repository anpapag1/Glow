# Security

## Supported versions

Fixes go into the [latest release](https://github.com/anpapag1/Glow/releases/latest). Older versions don't get their own.

## Reporting a problem

Please don't put the details of a security problem in a public issue. Open an
[issue](https://github.com/anpapag1/Glow/issues/new) that says only that you've found one, and I'll arrange a private way for you to
send the rest.

It helps to know the version of Glow and of macOS, what someone could do with the problem, and the steps to see it happen. If an added
effect is part of it, keep the file to send along.

I work on Glow in my own time, so an answer may take a few days. Once a fix is out, I'll credit you in the release notes if you'd like.

## What matters most

- An added effect (`.gloweffect`) that does more than draw on the screen
- A way to control Glow through its MCP server or its rules that you didn't set up
- A download that doesn't match the SHA-256 published with the release

Glow isn't notarized by Apple. That's known, and the [README](README.md#install) explains what it means when you install it.
