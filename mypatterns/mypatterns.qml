import MuseScore 3.0
import FileIO 3.0
import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.2
import QtQuick.Dialogs 1.2
import Qt.labs.folderlistmodel 2.2
import Qt.labs.settings 1.0

import "notehelper.js" as NoteHelper

//
// To Do
// - Warn on invalid pattern
// - Tie
// - Slur
//
//=============================================================================

MuseScore {
    menuPath: "Plugins.My Patterns"
    description: "Provides fast stock patterns entry"
    version: "1.0"
    id: pluginscope

    Component.onCompleted: {
        if (mscoreMajorVersion >= 4) {
            title = "My Patterns";
            thumbnailName = "DrumSetPatternsIcon.png";
        }
    }

    pluginType: "dock"
    dockArea: "left";
    

      
    //=============================================================================
    // Some groove definitions to start with
    // Each pattern has a name, a comma separated list of categories, and two strings, one for each voice
    //
    // Each entry in a voice is a sequence of
    // 1) a duration expressed as a number
    // 2) either a serie of notes expressed as "A4" "Bb5"
    //    or a "R" for Rest
    // 3) a series of articulation/feature: e.g. "." for staccato, "[" for Begin beam, ...
    
    // The number indicates the number of 16ths notes to be played -- e.g 2 = 8th name (quaver), 4 = quarter note (crotchet)

    property var patterns: {
        /*"Dummy": {
            "File": "General",
            "Categories": ["Rock", "Pop"],
            "Hands": "2F#4[. 2A4´^ 2C5!]",
            "Feet": "",
        },*/
    }

    property var categories:
    [
        "All Categories",
    ]

    // used to add the patterns to the list dynamically
    ListModel {
        id: patternsListModel
    }

    ListModel {
        id: categoriesListModel
    }

    ListModel {
        id: filesListModel
    }

    //=============================================================================
    // UI Definition
    width: 230

    GridLayout {
        anchors.fill: parent
        id: 'drumsetPatternsMainLayout'
        flow: GridLayout.TopToBottom
        columns:1

        Label {
            id: sourceFileLabel
            text: "Source: "
            font.bold: true
            Layout.topMargin: 10
            Layout.leftMargin: 10
            Layout.fillWidth: true
            //anchors.top: parent.top
        }

        ComboBox {
            id: filesCombo
            model: filesListModel
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.fillWidth: true
            onCurrentIndexChanged: fileSelectionChanged()
            //anchors.top: sourceFileLabel.bottom
        }

        Label {
            id: categoryLabel
            text: "Category: "
            font.bold: true
            Layout.topMargin: 10
            Layout.leftMargin: 10
            //anchors.top: filesCombo.bottom
        }


        ComboBox {
            id: categoriesCombo
            model: categoriesListModel
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.alignment: Qt.AlignLeft
            Layout.fillWidth: true
            onCurrentIndexChanged: categorySelectionChanged()
        }



        Label {
            id: patternLabel
            text: "Pattern: "
            font.bold: true
            Layout.leftMargin: 10
            //anchors.top: categoriesFillRow.bottom
        }

        ListView {
            id: patternsListView
            Layout.margins: 10
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 300
            Layout.preferredHeight: 900
            //anchors.top: patternLabel.bottom
            //anchors.bottom: dummySpacer.top
            focus: true
            clip: true
            
            model: patternsListModel
            delegate: Text {
                text: name
                width: patternsListView.width
                MouseArea {
                    anchors.fill: parent
                    onClicked: patternsListView.currentIndex = index
                    onDoubleClicked: {
                        patternsListView.currentIndex = index;
                        applyPattern();
                    }
                }
            }
            highlight: Rectangle {
                color: "lightsteelblue";
                radius: 5
            }
            highlightFollowsCurrentItem: true
            
            onCurrentItemChanged: selectedPatternChanged();
        }

        /*Label {
            id: dummySpacer
            //anchors.bottom: selectedPatternCategoriesLabel.top
            Layout.margins: 10
        }*/

        Label {
            id: selectedPatternCategoriesLabel
            font.italic: true
            Layout.fillWidth: true

            Layout.margins: 20
            //anchors.bottom: applyButton.top
        }

        RowLayout {
            RoundButton {
                id: applyButton
                text: qsTranslate("PrefsDialogBase", "Apply")
                font.bold: true
                radius: 5
                //anchors.bottom: drumsetPatternsMainLayout.bottom
                onClicked: applyPattern()
            }
            
            SpinBox {
                id: txtRepeat
                Layout.preferredHeight: 60
                from: 1
                to: 99
                stepSize: 1

                editable: false

            }

            
        }
    }

    //=============================================================================
    MessageDialog {
        id: errorDialog
        visible: false
        title: "DrumSet Patterns Error"
        text: "Lowest Note and Range must be numeric values"
        onAccepted: {
            close();
        }
    }

    //=============================================================================
    // Read .dp files and parse them to add more styles

    Timer {
        id: collectFiles
        interval: 25
        running: false
        onTriggered: readDrumPatternFiles();
    }

    FolderListModel {
        id: dsFiles
        nameFilters: ["*.dp"]
        showDirs: false
    }

    FileIO {
        id: patternFile
        onError: console.log("FileIO Error: " + msg)
    }

    function readDrumPatternFiles() {
        filesListModel.clear();
        filesListModel.append({
            "name": "All"
        });
        for (var i = 0; i < dsFiles.count; i++) {
            var fileName = dsFiles.get(i, "fileName");
            parseDrumPatternFile(fileName);
        }

        // setup the plugin category data & UI etc.
        setDefaults();
    }

    function parseDrumPatternFile(filename) {
        patternFile.source = dsFiles.folder + filename;

        // to add a category based on filename, but remove the ".dp" extension
        var fileNameTrimmed = filename.substr(0, filename.length - 3).trim();
        var categories = [];

        var fileContents = patternFile.read();
        var lines = fileContents.split(/\r?\n/);
        var patternAdded = false;

        for (var lineNo = 0; lineNo < lines.length; lineNo++) {
            var line = lines[lineNo];
            if (line.startsWith("//"))
                continue;
            if (line.trim().length == 0)
                continue;

            // not a comment, or blank, so assume it's a pattern name, followed by categories, hands and feet.
            var patternName = line.trim();
            var categoriesString = lines[++lineNo].trim();
            var hands = lines[++lineNo].trim();
            //var feet = lines[++lineNo].trim();
            var feet = "";

            // transform the categories to a string list, with each string trimmed
            categories = [];
            var categoriesStrings = categoriesString.split(',');
            categoriesStrings.sort();
            for (var c = 0; c < categoriesStrings.length; c++) {
                categories.push(categoriesStrings[c].trim());
            }
            categories.sort();

            // add to patterns!
            var nameToAdd = patternName.trim();
            var varNo = 0;
            
            if (!patterns) {
                console.log("initiallising `patterns`");
                patterns={};
            }
            
            while (!(patterns[nameToAdd] === undefined)) {
                varNo++;
                nameToAdd = patternName.trim() + " (" + varNo + ")";
            }

            patterns[nameToAdd] = {
                "File": fileNameTrimmed,
                "Categories": categories,
                "Hands": hands,
                "Feet": feet
            };
            patternAdded = true;
        }

        if (patternAdded) {
            filesListModel.append({
                "name": fileNameTrimmed
            });
        }
    }

    //=============================================================================
    //

    function fileSelectionChanged() {
        var selectedFileIndex = filesCombo.currentIndex;
        var selectedFile = filesListModel.get(selectedFileIndex).name;
        var allFiles = (selectedFile == "All")

        var cats = [];

        // TODO: ideally this should also be mapped when we read the files...
        for (var p in patterns) {
            var pattern = patterns[p];
            if (!allFiles && (pattern.File != selectedFile))
                continue;
            for (var c in pattern.Categories) {
                if (arrayContains(cats, pattern.Categories[c]))
                    continue;
                cats.push(pattern.Categories[c]);
            }
        }

        cats.sort();

        categoriesListModel.clear();
        categoriesListModel.append({
            "name": "All Categories"
        });

        for (var fc in cats) {
            categoriesListModel.append({
                "name": cats[fc]
            });
        }

        categoriesCombo.currentIndex = categoriesCombo.find("All Categories"); // All Categories.
    }

    //=============================================================================
    //

    function categorySelectionChanged() {
        var selectedFileIndex = filesCombo.currentIndex;
        var selectedFileName = filesListModel.get(selectedFileIndex).name;

        var selectedCategoryIndex = categoriesCombo.currentIndex;
        if (selectedCategoryIndex < 0)
            return;

        var selectedCategoryName = categoriesListModel.get(selectedCategoryIndex).name;

        patternsListModel.clear();
        var patternsList = [];
        var allFiles = (selectedFileName == "All");
        var allCategories = (selectedCategoryName == "All Categories");

        for (var p in patterns) {
            var pattern = patterns[p];
            if ((allFiles || pattern.File == selectedFileName)
                 && (allCategories || arrayContains(pattern.Categories, selectedCategoryName))
                 ) {
                patternsList.push(p);
            }
        }

        patternsList.sort();

        for (var p in patternsList) {
            patternsListModel.append({
                "name": patternsList[p]
            })
        }

        patternsListView.currentIndex = 0;

    }

    
    //=============================================================================

    function selectedPatternChanged() {
        selectedPatternCategoriesLabel.text = "";
        if (patternsListView.currentIndex < 0) {
            return;
        }

        if (patternsListView.currentItem == null)
            return;

        var selectedPattern = patterns[patternsListView.currentItem.text];

        var bars = selectedPattern.Hands.split('|').length;

        // make the list of categories into a single string
        selectedPatternCategoriesLabel.text = selectedPattern.Categories.join(", ") + "\r\n" + bars + " bar" + ((bars > 1) ? "s" : "");

    }

    //=============================================================================

    function arrayContains(arr, val) {
        for (var a in arr) {
            if (arr[a] === val)
                return true;
        }
        return false;
    }

    //=============================================================================

    function setDefaults() {
        // build the list of categories included in each pattern
        // TODO: this should probably be done when we're reading the files, rather than later...
        for (var p in patterns) {
            var pattern = patterns[p]

                for (var c in pattern.Categories) {
                    var cat = pattern.Categories[c].trim()
                        if (arrayContains(categories, cat))
                            continue;
                        categories.push(cat);
                }
        }

        // populate the categories combobox
        categories.sort();
        categoriesListModel.clear();
        categoriesListModel.append({
            "name": "All Categories"
        });

        for (var c in categories) {
            categoriesListModel.append({
                "name": categories[c]
            });
        }

        // this will trigger the categories listview to be populated with "All Categories" initially
        // which will trigger the patterns listview to be populated with all patterns
        filesCombo.currentIndex = filesCombo.find("All");
    }

    function initialiseScoreChanges() {
        curScore.startCmd();
    }

    function finaliseScoreChanges() {
        curScore.endCmd()
    }

    //=============================================================================

    function applyPattern() {
        if (!validScoreSelection()) {
            return;
        }

        console.log("Appying pattern");

        var selectedPattern = patterns[patternsListView.currentItem.text];

        var startTick = 0;
        var endTick = 9999999999;
        var track = 0;

        var selection = curScore.selection;
        var cursor = curScore.newCursor();

        if (selection !== null) {
            //
            var el = selection.elements[0];
            track=el.track;
            var parent = el;
            while (parent && parent.type !== Element.SEGMENT) {
                parent = parent.parent;
            }
            if (parent) {
                startTick = parent.tick;
            } else
                endTick = 9999999999;

            console.log("Position for SELECTION: " + startTick);

        } else {
            cursor.rewind(Cursor.SELECTION_START);
            startTick = cursor.tick;
            cursor.rewind(Cursor.SELECTION_END);

            // this can happen if an element is selected, not an entire bar
            if (startTick == cursor.tick) {
                endTick = 9999999999;
            } else {
                // this happens when the selection includes  the last measure of the score.
                // rewind(Cursor.SELECTION_END) goes behind the last segment (where there's none) and sets tick=0
                if (cursor.tick == 0) {
                    endTick = curScore.lastSegment.tick; // last possible one is a 16th prior to the end
                } else {
                    endTick = cursor.tick;
                }
            }
            console.log("Position for CURSOR: " + startTick);
            track=curScore.selection.startStaff*4;
        }

        initialiseScoreChanges();
        

        cursor.rewindToTick(startTick);
        cursor.track=track;
        addVoice(selectedPattern.Hands, cursor, track, startTick, endTick, txtRepeat.value);


        finaliseScoreChanges();

        cursor.next();
        var el = cursor.element;
        if (el) {
              if (el.type === Element.CHORD)
                  el = el.notes[0];
              curScore.selection.select(el);
              }
    }

    //=============================================================================
    // Ensure the user has selected at least one bar in only one staff

    function validScoreSelection() {

        if (curScore.selection == undefined || curScore.selection.elements.length < 1) // no selection
        {
            errorDialog.text = "Error: No bars are selected.\nPlease select at least one element in only one staff";
            errorDialog.open();
            return false;
        }

        if (curScore.selection.endStaff - curScore.selection.startStaff > 1) {
            errorDialog.text = "Error: More than one staff is selected\nPlease select at least one bar in only one staff";
            errorDialog.open();
            return false;
        }

        return true;

    }

    //=============================================================================

    function addVoice(pattern, cursor, track, startTick, endTick, count) {

        console.log("Appying voice "+count+"x : " + pattern);

        var duration = 0;
        var instruments = "";

        cursor.rewind(Cursor.SCORE_START);
        cursor.rewindToTick(startTick);

        cursor.staffIdx = (track/4) | 0;
        cursor.voice = track % 4;

        // 1) Extract the pattern from its String representation
        var rgC = /^([\d]?)(R|(([A-Za-z](##|#|x|b|bb)?\d+)+))([\.´!+^_\[\]]*)$/;
        var rgN = /[A-Za-z](##|#|x|b|bb)?\d+/g;
        var pp = pattern.split(/[-| ]/);
        console.log("Found " + pp.length + " chords");
        var chords = [];
        for (var i = 0; i < pp.length; i++) {
            var instr = pp[i].trim();
            //console.log("Instruction " + i + ": " + instr);
            var split = rgC.exec(instr);
            if (!split)
                continue;
            console.log(split);
            // - durée
            var duration = split[1];
            if (!duration)
                duration = 4;
            // - notes
            var _notes = split[2];
            console.log(_notes);
            var notes = (_notes === "R") ? [] : _notes.match(rgN);
            for (var n = 0; n < notes.length; n++) {
                var name = notes[n];
                var note = NoteHelper.buildPitchedNote(name);
                notes[n] = note;
            }
            // - features
            var features = split[6];
            if (features) {
                features = features.split("");
            } else {
                features = [];
            }

            var chord = {
                "duration": duration,
                "notes": notes,
                "features": features
            };

            console.log(JSON.stringify(chord));

            chords.push(chord);

        }

        // 2) Pushing the pattern to the score
        var c = -1;
        while (cursor.segment && cursor.tick < endTick) {
            c++;
            var ic=c % chords.length;
            var occ=Math.trunc(c/chords.length);
            if(occ>=count) {
                break;
            }


            var t = cursor.tick;
            var chord = chords[ic];

            var success = (c === 0) ? true : cursor.next();
            if (!success) {
                console.error("failed to move to the next position at c=" + c);
                break;
            }

            console.log("Chord " + ic + ": " + JSON.stringify(chord));

            duration = chord.duration;

            var chordRest
            chordRest = addNotes(duration, chord, cursor);

            cursor.rewindToTick(chordRest.parent.tick);

        }

    }

    //=============================================================================

    function addRest(duration, cursor) {
        setDuration(duration, cursor);
        cursor.addRest();
    }

    property var tieFromTick: -1;
    property var slurFromTick: -1;

    //=============================================================================
    function addNotes(numberOf16ths, chord, cursor) {
        var addAccent = false;
        var addTremolo = false;
        var beamMode = 0; // AUTO
        var tieFromHere = false;
        var addSlur = false;

        removeElement(cursor.element); // replace whatever we have by a rest

        var chordRest = cursor.element;
        var cur_time = cursor.segment.tick;

        if (!chordRest) {
            console.error("could not find an element at cursor");
            return;
        }

        var realDuration = fraction(numberOf16ths, 16);

        console.log("Chord: " + chord);

        if (chord.notes.length === 0) {
            // REST: j'ajoute une note bidon de la bonne durée que je retire après
            chordRest = NoteHelper.restToNote(chordRest, 66, realDuration);
            removeElement(chordRest);
            cursor.rewindToTick(cur_time);
            chordRest = cursor.element;

        } else {
            chordRest = NoteHelper.restToChord(chordRest, chord.notes, realDuration); // !! ne fonctionne que si "chordRest" est un "REST"
        }

        // features
        if (chordRest) {
            cursor.rewindToTick(cur_time); // cursor has been moved on the next segment, so need to go back
            for (var inst = 0; inst < chord.features.length; inst++) {
                switch (chord.features[inst]) {
                case '+':
                    tieFromHere = true;
                    break;

                case '!':
                    var s = newElement(Element.ARTICULATION);
                    s.symbol = "articAccentAbove";
                    cursor.add(s);
                    break;

                case '.':
                    var s = newElement(Element.ARTICULATION);
                    s.symbol = SymId.articStaccatoAbove ;
                    cursor.add(s);
                    break;

                case '´':
                    var s = newElement(Element.ARTICULATION);
                    s.symbol = SymId.articStressAbove ;
                    cursor.add(s);
                    break;

                case '[':
                    beamMode = 1; // BEGIN
                    break;

                case '^':
                    beamMode = 2; // MID
                    break;

                case ']':
                    beamMode = 2; // MID
                    break;

                case '_':
                    addSlur = true;
                    break;
                }

            }

            chordRest.beamMode = beamMode;


            if (slurFromTick === -1 && addSlur) {
                slurFromTick = cur_time;
            }

        } else
            console.log("No ChordRest after restToChord");

        /*
        / gosh this is ugly
        // it causes the note at the start of the tie to be selected, which mau cause an audio event
        // and it resets the selection.. surely there's a better way!
        if (tieFromTick >= 0) {
        var currentTick = cursor.tick;
        cursor.rewindToTick(tieFromTick);
        for (var i = 0; i < cursor.element.notes.length; i++) {
        curScore.selection.select(cursor.element.notes[i], false);
        cmd("tie");
        }
        cursor.rewindToTick(currentTick);
        tieFromTick = -1;
        }
         */

        // there might be a problem here when trying to add an accent to roll to last segment
        if (addAccent || tieFromHere) {
            cursor.rewindToTick(cur_time); // cursor has been moved on the next segment, so need to go back
            if (addAccent) {}
            if (tieFromHere) {
                tieFromTick = cursor.tick;
            }

        }

        if (slurFromTick !== -1 && !addSlur) {
            // This element must not be under a slur => we stop the slur here
            // TODO
            slurFromTick = -1;
        }

        return chordRest;
    }

    //=============================================================================

    property var durations: {
        1: [1, 16],
        2: [1, 8],
        3: [3, 16],
        4: [1, 4],
        5: [5, 16],
        6: [3, 8],
        7: [7, 16],
        8: [1, 2]
    }

    function setDuration(numberOf16ths, cursor) {
        if (durations[numberOf16ths] == "undefined")
            return;
        cursor.setDuration(durations[numberOf16ths][0], durations[numberOf16ths][1]);
    }

    //=============================================================================

    onRun: {
        if (!// MS 3.3 & higher, and MS 4.x are all supported.
            ((mscoreMajorVersion == 3 && mscoreMinorVersion >= 3) ||
                (mscoreMajorVersion == 4))) {
            versionError.open()

            if (typeof(quit) === 'undefined') {
                Qt.quit()
            } else {
                quit()
            }

            return;
        }

        var workingDirectory = Qt.resolvedUrl(".");
        dsFiles.folder = workingDirectory;

        // the timer is required so that the FolderListModel can do its work, and has time to read
        // the plugin directory for the .dp files.
        // after parsing any files, it will then call setDefaults() to set up the plugin data
        collectFiles.running = true;

        // setDefaults();
    }

}
