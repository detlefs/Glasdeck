# Security

Please report a vulnerability privately with **Report a vulnerability** on the Security tab of this repository, not in a public issue. Include the version, the steps and the possible effect. Never include real tokens.

Only the latest version gets fixes.

Points that deserve special attention:

- Profiles and themes can come from other people. Values are checked and limited when a file is read, and every shell command and HTTP request has to be confirmed once with its full text.
- Tokens are stored in the keychain and never in a profile. Requests of a connection do not follow redirects.
- A self-signed certificate is accepted only after the user has confirmed its fingerprint.
- The app is not sandboxed, because it reads the touch panel and runs commands. It uses the hardened runtime.
