---
id: 3
name: launch-at-login
description: Settings toggle that registers the app as a login item so the server is always on
---

# 3-launch-at-login

## Goal

An "Open at login" toggle in Settings, using `SMAppService.mainApp`, so the always-on server (the user's choice
in the design discussion: about 0.3–0.4 GB idle, no warm-up wait) survives a reboot without a manual start.

## Background

Idea only. The enabled flag already persists (spec #1), so once the app starts it turns itself back on; what is
missing is starting the app. `SMAppService` may need the app in `/Applications` or `~/Applications` and signed;
check with the ad-hoc signed build.

## Approach

(To be written when picked up.)

## Verification

(To be written when picked up.)

## Out of scope

(To be written when picked up.)

## Result

(Filled in when the spec is done or dropped: what was built, decisions, numbers, follow-ups.)
