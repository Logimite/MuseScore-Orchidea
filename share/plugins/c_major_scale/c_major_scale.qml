//=============================================================================
//  MuseScore
//  Music Composition & Notation
//
//  C Major Scale Generator Plugin
//
//  This plugin generates a C Major scale when triggered
//
//  This program is free software; you can redistribute it and/or modify
//  it under the terms of the GNU General Public License version 2
//  as published by the Free Software Foundation and appearing in
//  the file LICENCE.GPL
//=============================================================================

import QtQuick 2.2
import MuseScore 3.0

MuseScore {
   version: "1.0"
   description: "This plugin generates a C Major scale"
   title: "C Major Scale Generator"
   pluginType: "dialog"
   categoryCode: "composing-arranging-tools"
   thumbnailName: "c_major_scale.png"
   requiresScore: true

   function generateCMajorScale() {
      console.log("Generating C Major scale...");

      var cursor = curScore.newCursor();
      cursor.rewind(0); // start at the beginning of the score

      // C Major scale pitches (MIDI note numbers): C4, D4, E4, F4, G4, A4, B4, C5
      var cMajorScale = [60, 62, 64, 65, 67, 69, 71, 72];

      // TPC values for C Major scale notes (14=C, 16=D, 18=E, 13=F, 15=G, 17=A, 19=B)
      var cMajorScaleTpc = [14, 16, 18, 13, 15, 17, 19, 14];

      curScore.startCmd();

      for (var i = 0; i < cMajorScale.length; i++) {
         cursor.setDuration(1, 4); // quarter note duration
         cursor.addNote(cMajorScale[i]);

         // Move to next position
         if (i < cMajorScale.length - 1) {
            cursor.next();
         }
      }

      curScore.endCmd();
      console.log("C Major scale generated successfully!");
   }

   onRun: {
      if (typeof curScore === 'undefined' || curScore == null) {
         console.log("No score open. Creating new score...");
         // If no score is open, we need to create one first
         // This would require additional API calls that may not be available
         // For now, we'll just generate the scale in the current score
         console.log("Please open or create a score first.");
         quit();
         return;
      }

      generateCMajorScale();
      quit();
   }
}
