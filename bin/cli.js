#!/usr/bin/env node
'use strict';

// Entry point for `agent-handoff-kit` and `ahk`. The commands live in src/cli.js.

const major = Number(process.versions.node.split('.')[0]);
if (!(major >= 18)) {
  console.error(`error: Node.js 18 or newer is required (this is ${process.versions.node})`);
  process.exit(1);
}

require('../src/cli.js')
  .main(process.argv.slice(2))
  .then((code) => process.exit(code))
  .catch((error) => {
    console.error(error && error.message ? error.message : String(error));
    process.exit(1);
  });
