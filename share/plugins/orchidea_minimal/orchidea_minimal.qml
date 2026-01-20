import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3
import MuseScore 3.0

MuseScore {
   id: orchideaPlugin
   version: "1.0"
   description: "Minimal Orchidea connection.txt importer"
   title: "Orchidea Minimal"
   pluginType: "dialog"
   categoryCode: "composing-arranging-tools"
   requiresScore: true

   width: 600
   height: 800

   property real sampleRate: 44100
   property real bpm: 120

   property var orchestralOrder: [
      "Picc", "Fl", "Ob", "EH", "ClBb", "BClBb", "Bn",
      "Hn", "TpC", "TTbn", "BTb",
      "Vns", "Vas", "Vcs", "Cb"
   ]

   function noteToPitch(noteName) {
      var noteMap = {
         "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
         "E": 4, "Fb": 4, "E#": 5, "F": 5, "F#": 6, "Gb": 6,
         "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10,
         "B": 11, "Cb": 11, "B#": 0
      }
      var match = noteName.trim().match(/^([A-G][#b]?)(-?\d+)$/)
      if (!match) return 60
      var note = match[1]
      var octave = parseInt(match[2])
      return (octave + 1) * 12 + noteMap[note]
   }

   function samplesToMs(samples) {
      return (samples / sampleRate) * 1000
   }

   function msToDuration(durationMs) {
      var quarterNoteDuration = 60000 / bpm
      var quarters = durationMs / quarterNoteDuration
      var durations = [[4, 1], [2, 1], [1, 1], [1, 2], [1, 4], [3, 2], [3, 4], [3, 8]]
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

   function parseConnectionData(content) {
      var lines = content.split('\n')
      var segments = []
      var currentSegment = null
      var uniqueInstruments = []

      for (var i = 0; i < lines.length; i++) {
         var line = lines[i].trim()
         if (line === "") continue

         if (line.indexOf(">") === 0) {
            if (currentSegment) segments.push(currentSegment)
            var parts = line.substring(1).trim().split(/\s+/)
            currentSegment = {
               number: parseInt(parts[0]),
               startSample: parseFloat(parts[1]),
               notes: []
            }
         } else if (line !== "-") {
            var parts = line.split(/\s+/)
            if (parts.length >= 5) {
               var instrument = parts[1]
               if (uniqueInstruments.indexOf(instrument) === -1) {
                  uniqueInstruments.push(instrument)
               }
               if (currentSegment) {
                  currentSegment.notes.push({
                     durationSamples: parseInt(parts[0]),
                     durationMs: samplesToMs(parseInt(parts[0])),
                     instrument: instrument,
                     style: parts[2],
                     pitch: parts[3],
                     dynamics: parts[4]
                  })
               }
            }
         }
      }

      if (currentSegment) segments.push(currentSegment)

      var sortedInstruments = []
      for (var i = 0; i < orchestralOrder.length; i++) {
         if (uniqueInstruments.indexOf(orchestralOrder[i]) !== -1) {
            sortedInstruments.push(orchestralOrder[i])
         }
      }

      return {
         instruments: sortedInstruments,
         segments: segments
      }
   }

   function createScoreFromData(data) {
      if (data.segments.length === 0) return

      var instrumentToStaff = {}
      for (var i = 0; i < data.instruments.length; i++) {
         instrumentToStaff[data.instruments[i]] = i
      }

      curScore.startCmd()

      var cursors = []
      for (var s = 0; s < curScore.nstaves; s++) {
         var cursor = curScore.newCursor()
         cursor.rewind(0)
         cursor.staffIdx = s
         cursor.voice = 0
         cursors.push(cursor)
      }

      for (var segIdx = 0; segIdx < data.segments.length; segIdx++) {
         var segment = data.segments[segIdx]
         var notesByInstrument = {}

         for (var noteIdx = 0; noteIdx < segment.notes.length; noteIdx++) {
            var noteData = segment.notes[noteIdx]
            var inst = noteData.instrument
            if (!(inst in notesByInstrument)) {
               notesByInstrument[inst] = []
            }
            notesByInstrument[inst].push(noteData)
         }

         for (var instIdx = 0; instIdx < data.instruments.length; instIdx++) {
            var inst = data.instruments[instIdx]
            var staffIdx = instrumentToStaff[inst]
            var cursor = cursors[staffIdx]

            if (inst in notesByInstrument) {
               var notes = notesByInstrument[inst]
               var firstNote = notes[0]
               var midiPitch = noteToPitch(firstNote.pitch)
               var adjustedDurationMs = firstNote.durationMs / 4
               var noteDuration = msToDuration(adjustedDurationMs)

               cursor.setDuration(noteDuration[0], noteDuration[1])
               cursor.addNote(midiPitch)

               if (cursor.element) {
                  var dynamicsText = newElement(Element.STAFF_TEXT)
                  dynamicsText.text = firstNote.dynamics
                  dynamicsText.placement = Placement.BELOW
                  cursor.add(dynamicsText)
               }

               for (var i = 1; i < notes.length; i++) {
                  var note = notes[i]
                  midiPitch = noteToPitch(note.pitch)
                  if (cursor.element && cursor.element.type === Element.CHORD) {
                     var newNote = newElement(Element.NOTE)
                     newNote.pitch = midiPitch
                     cursor.element.add(newNote)
                  }
               }
            } else {
               var segmentDurationMs
               if (segIdx < data.segments.length - 1) {
                  segmentDurationMs = samplesToMs(data.segments[segIdx + 1].startSample - segment.startSample)
               } else {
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
               cursor.setDuration(segmentDuration[0], segmentDuration[1])
               cursor.addRest()
            }
         }

         for (var s = 0; s < cursors.length; s++) {
            cursors[s].next()
         }
      }

      curScore.endCmd()
   }

   function processConnectionData(data) {
      if (!curScore) return false
      var parsedData = parseConnectionData(data)
      if (parsedData.segments.length === 0) return false
      createScoreFromData(parsedData)
      return true
   }

   ColumnLayout {
      anchors.fill: parent
      anchors.margins: 10
      spacing: 10

      Label {
         text: "Paste Orchidea connection.txt:"
         font.bold: true
      }

      ScrollView {
         Layout.fillWidth: true
         Layout.fillHeight: true

         TextArea {
            id: connectionInput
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
            text: "Import"
            Layout.preferredWidth: 100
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
