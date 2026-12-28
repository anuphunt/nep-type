## MODIFIED Requirements

### Requirement: Speed budget

After `neptype_voice_session_finish` is called for 15 s of speech, the final text SHALL be
returned within 1.5 s on each platform's reference device. While voice
typing is turned on for Intel Macs, missing this budget there SHALL be stated in the release
notes, and over 3 s voice typing SHALL be turned off there. `mac-voice-typing` says when it
is turned on.

#### Scenario: Final text arrives in time

- **WHEN** a 15 s fixture clip is fed in real-time-sized chunks and finished on a reference device
- **THEN** finish returns within 1.5 s
