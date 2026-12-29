# The app's and the keyboard's sources, compiled into one test program. $project is platforms/ios.
sources=$(ls "$project"/NepTypeMobile/*.swift "$project"/NepTypeKeyboard/*.swift "$project"/../../Sources/NepaliCore/*.swift \
  "$project"/../../Sources/VoiceDictation/VoiceLibrary.swift "$project"/../../Sources/VoiceDictation/VoiceAudio.swift "$project"/../../Sources/VoiceDictation/VoiceClock.swift "$project"/../../Sources/VoiceDictation/VoicePreferences.swift "$project"/../../Sources/VoiceDictation/VoiceFakes.swift "$project"/NepTypeVoiceActivity/VoiceActivity.swift)
