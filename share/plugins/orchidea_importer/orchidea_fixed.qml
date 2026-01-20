//=============================================================================
//  MuseScore - Orchidea Connection.txt Importer
//  Fixed version with proper instrument mapping
//=============================================================================

import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3
import MuseScore 3.0

MuseScore {
   id: orchideaPlugin
   version: "1.0"
   description: "Imports Orchidea connection.txt with proper instrument mapping"
   title: "Orchidea Importer"
   pluginType: "dialog"
   categoryCode: "composing-arranging-tools"
   thumbnailName: "orchidea_importer.png"
   requiresScore: true

   width: 600
   height: 800

   // Test data
   property string connectionData: "

"

   property real sampleRate: 44100
   property real bpm: 120

   // Instrument abbreviation to full name mapping
   property var instrumentMap: {
      // Woodwinds
      "Picc": "Piccolo",
      "Fl": "Flute",
      "Ob": "Oboe",
      "EH": "English Horn",
      "ClBb": "Bb Clarinet",
      "BClBb": "Bass Clarinet",
      "Bn": "Bassoon",
      // Brass
      "Hn": "Horn in F",
      "TpC": "Trumpet in C",
      "TTbn": "Tenor Trombone",
      "BTb": "Bass Tuba",
      // Strings
      "Vns": "Violin",
      "Vas": "Viola",
      "Vcs": "Cello",
      "Cb": "Contrabass"
   }

   // Orchestral score order
   property var orchestralOrder: [
      "Picc", "Fl", "Ob", "EH", "ClBb", "BClBb", "Bn",  // Woodwinds
      "Hn", "TpC", "TTbn", "BTb",                       // Brass
      "Vns", "Vas", "Vcs", "Cb"                         // Strings
   ]

   // Note name to MIDI pitch
   function noteToPitch(noteName) {
      var noteMap = {
         "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
         "E": 4, "Fb": 4, "E#": 5, "F": 5, "F#": 6, "Gb": 6,
         "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10,
         "B": 11, "Cb": 11, "B#": 0
      }

      noteName = noteName.trim()
      var match = noteName.match(/^([A-G][#b]?)(-?\d+)$/)
      if (!match) {
         console.log("Invalid note: '" + noteName + "', using C4")
         return 60
      }

      var note = match[1]
      var octave = parseInt(match[2])

      if (!(note in noteMap)) {
         note = "C"
      }

      return (octave + 1) * 12 + noteMap[note]
   }

   // Convert samples to milliseconds
   function samplesToMs(samples) {
      return (samples / sampleRate) * 1000
   }

   // Convert milliseconds to duration
   function msToDuration(durationMs) {
      var quarterNoteDuration = 60000 / bpm
      var quarters = durationMs / quarterNoteDuration

      var durations = [
         [4, 1], [2, 1], [1, 1], [1, 2], [1, 4],
         [3, 2], [3, 4], [3, 8]
      ]

      var bestMatch = [1, 1]
      var bestDiff = 999999

      for (var i = 0; i < durations.length; i++) {
         var testQuarters = durations[i][0] / durations[i][1]
         var diff = Math.abs(quarters - testQuarters)
         if (diff < bestDiff) {
            bestDiff = diff
            bestMatch = durations[i]
         }
      }

      return bestMatch
   }

   // Parse connection.txt data
   function parseConnectionData(content) {
      var lines = content.split('\n')
      var segments = []
      var currentSegment = null
      var uniqueInstruments = []

      for (var i = 0; i < lines.length; i++) {
         var line = lines[i].trim()
         if (line === "") continue

         // Segment header: >0 4095
         if (line.indexOf(">") === 0) {
            if (currentSegment) {
               segments.push(currentSegment)
            }

            var parts = line.substring(1).trim().split(/\s+/)
            currentSegment = {
               number: parseInt(parts[0]),
               startSample: parseFloat(parts[1]),
               notes: []
            }
            console.log("Segment " + currentSegment.number)
         }
         // Silent: -
         else if (line === "-") {
            // Skip silent entries
         }
         // Note line: 79871 Fl ord A4 pp /Fl-ord-A4-pp.wav
         else {
            var parts = line.split(/\s+/)
            if (parts.length >= 5) {
               var durationSamples = parseInt(parts[0])
               var instrument = parts[1]
               var style = parts[2]
               var pitch = parts[3]
               var dynamics = parts[4]

               // Track unique instruments
               if (uniqueInstruments.indexOf(instrument) === -1) {
                  uniqueInstruments.push(instrument)
               }

               var note = {
                  durationSamples: durationSamples,
                  durationMs: samplesToMs(durationSamples),
                  instrument: instrument,
                  style: style,
                  pitch: pitch,
                  dynamics: dynamics
               }

               if (currentSegment) {
                  currentSegment.notes.push(note)
                  console.log("  " + instrument + " " + pitch + " " + dynamics)
               }
            }
         }
      }

      if (currentSegment) {
         segments.push(currentSegment)
      }

      // Sort instruments by orchestral order
      var sortedInstruments = []
      for (var i = 0; i < orchestralOrder.length; i++) {
         if (uniqueInstruments.indexOf(orchestralOrder[i]) !== -1) {
            sortedInstruments.push(orchestralOrder[i])
         }
      }

      console.log("\nFound " + sortedInstruments.length + " instruments: " + sortedInstruments.join(", "))
      console.log("Found " + segments.length + " segments")

      return {
         instruments: sortedInstruments,
         segments: segments
      }
   }

   // Create score from parsed data
   function createScoreFromData(data) {
      console.log("\n=== Creating Score ===")

      if (data.segments.length === 0) {
         console.log("ERROR: No segments")
         return
      }

      // Create instrument to staff index mapping
      var instrumentToStaff = {}
      for (var i = 0; i < data.instruments.length; i++) {
         instrumentToStaff[data.instruments[i]] = i
      }

      console.log("Instrument to staff mapping:")
      for (var inst in instrumentToStaff) {
         console.log("  " + inst + " (" + instrumentMap[inst] + ") -> Staff " + instrumentToStaff[inst])
      }

      curScore.startCmd()

      // Create cursors for each instrument staff
      var cursors = []
      for (var s = 0; s < curScore.nstaves; s++) {
         var cursor = curScore.newCursor()
         cursor.rewind(0)
         cursor.staffIdx = s
         cursor.voice = 0
         cursors.push(cursor)
      }

      console.log("\nCreated " + cursors.length + " cursors for " + curScore.nstaves + " staves")

      // Process each segment
      for (var segIdx = 0; segIdx < data.segments.length; segIdx++) {
         var segment = data.segments[segIdx]
         console.log("\n=== Processing Segment " + segment.number + " ===")

         // Group notes by instrument
         var notesByInstrument = {}
         for (var noteIdx = 0; noteIdx < segment.notes.length; noteIdx++) {
            var noteData = segment.notes[noteIdx]
            var inst = noteData.instrument

            if (!(inst in notesByInstrument)) {
               notesByInstrument[inst] = []
            }
            notesByInstrument[inst].push(noteData)
         }

         // Add notes OR rests for each instrument staff
         for (var instIdx = 0; instIdx < data.instruments.length; instIdx++) {
            var inst = data.instruments[instIdx]
            var staffIdx = instrumentToStaff[inst]
            var cursor = cursors[staffIdx]

            // Check if this instrument has notes in this segment
            if (inst in notesByInstrument) {
               var notes = notesByInstrument[inst]
               console.log(inst + " (" + instrumentMap[inst] + ") on staff " + staffIdx + ": " + notes.length + " note(s)")

               // Add first note with its individual duration (divided by 4)
               var firstNote = notes[0]
               var midiPitch = noteToPitch(firstNote.pitch)
               var adjustedDurationMs = firstNote.durationMs / 4
               var noteDuration = msToDuration(adjustedDurationMs)

               console.log("  Adding: " + firstNote.pitch + " (MIDI " + midiPitch + ") " + firstNote.dynamics + " " + firstNote.style + " " + noteDuration[0] + "/" + noteDuration[1] + " (" + adjustedDurationMs + "ms)")
               cursor.setDuration(noteDuration[0], noteDuration[1])
               cursor.addNote(midiPitch)

               // Add dynamics marking
               if (cursor.element) {
                  var dynamicsText = newElement(Element.STAFF_TEXT)
                  dynamicsText.text = firstNote.dynamics
                  dynamicsText.placement = Placement.BELOW
                  cursor.add(dynamicsText)

                  // Add playing technique if not "ord" (ordinario is default)
                  if (firstNote.style !== "ord") {
                     var techniqueText = newElement(Element.STAFF_TEXT)
                     if (firstNote.style === "pizz") {
                        techniqueText.text = "pizz."
                     } else {
                        techniqueText.text = firstNote.style
                     }
                     techniqueText.placement = Placement.ABOVE
                     cursor.add(techniqueText)
                  }
               }

               // Add remaining notes as chord tones
               for (var i = 1; i < notes.length; i++) {
                  var note = notes[i]
                  midiPitch = noteToPitch(note.pitch)
                  console.log("  Chord tone: " + note.pitch + " (MIDI " + midiPitch + ")")

                  // Add note to current chord
                  if (cursor.element && cursor.element.type === Element.CHORD) {
                     var newNote = newElement(Element.NOTE)
                     newNote.pitch = midiPitch
                     cursor.element.add(newNote)
                  }
               }
            } else {
               // Instrument is silent - add rest with segment duration (time until next segment, divided by 4)
               var segmentDurationMs
               if (segIdx < data.segments.length - 1) {
                  segmentDurationMs = samplesToMs(data.segments[segIdx + 1].startSample - segment.startSample)
               } else {
                  // Last segment - use longest note duration in segment
                  var maxDuration = 0
                  for (var noteIdx = 0; noteIdx < segment.notes.length; noteIdx++) {
                     if (segment.notes[noteIdx].durationMs > maxDuration) {
                        maxDuration = segment.notes[noteIdx].durationMs
                     }
                  }
                  segmentDurationMs = maxDuration
               }
               var adjustedRestDurationMs = segmentDurationMs / 4
               var segmentDuration = msToDuration(adjustedRestDurationMs)
               console.log(inst + " (" + instrumentMap[inst] + ") on staff " + staffIdx + ": REST " + segmentDuration[0] + "/" + segmentDuration[1])
               cursor.setDuration(segmentDuration[0], segmentDuration[1])
               cursor.addRest()
            }
         }

         // Advance all cursors for next segment
         console.log("Advancing cursors...")
         for (var s = 0; s < cursors.length; s++) {
            cursors[s].next()
         }
      }

      curScore.endCmd()
      console.log("\n=== COMPLETE ===")
   }

   function processConnectionData(data) {
      console.log("==============================================")
      console.log("Orchidea Importer - Instrument Mapped")
      console.log("==============================================\n")

      if (!curScore) {
         console.log("ERROR: No score open")
         return false
      }

      console.log("Parsing data...")
      var parsedData = parseConnectionData(data)

      if (parsedData.segments.length === 0) {
         console.log("ERROR: No segments found")
         return false
      }

      createScoreFromData(parsedData)

      console.log("\n==============================================")
      console.log("Done!")
      console.log("==============================================")
      return true
   }

   ColumnLayout {
      anchors.fill: parent
      anchors.margins: 10
      spacing: 10

      Label {
         text: "Paste your Orchidea connection.txt content below:"
         font.bold: true
      }

      ScrollView {
         Layout.fillWidth: true
         Layout.fillHeight: true

         TextArea {
            id: connectionInput
            text: connectionData
            wrapMode: TextEdit.NoWrap
            font.family: "Courier"
            selectByMouse: true
            placeholderText: "Paste connection.txt here..."
         }
      }

      RowLayout {
         Layout.fillWidth: true
         spacing: 10

         Button {
            text: "Import to Score"
            Layout.preferredWidth: 150
            onClicked: {
               if (processConnectionData(connectionInput.text)) {
                  orchideaPlugin.parent.Window.window.close()
               }
            }
         }

         Item { Layout.fillWidth: true }

         Button {
            text: "Cancel"
            Layout.preferredWidth: 100
            onClicked: {
               orchideaPlugin.parent.Window.window.close()
            }
         }
      }
   }
}
