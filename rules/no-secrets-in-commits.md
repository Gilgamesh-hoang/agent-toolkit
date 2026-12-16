# No secrets in commits

Never stage or commit a file that looks like it holds a credential: `.env`,
`*.pem`, `*_rsa`, anything named `credentials*` or `secrets*`, or a diff hunk
containing a string matching `api[_-]?key`, `token`, `-----BEGIN`. Ask the
user to confirm before committing such a file even when they named it
explicitly.
