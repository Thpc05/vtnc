.pragma library
// Colors, font sizes, corners and spaces, all here. A .js, not a singleton: an
// error here doesn't stop the shell from opening.

// What widgets get as their "theme" property. Text and icons use "foreground",
// which comes from the island, in vtnc.json.
var widget = Object.freeze({
    fontSize: 15,
    cornerRadius: 12, // fields and list rows
    cornerRadiusSmall: 6, // highlights and small boxes
    spacing: 8, // between the parts of a widget
    iconSpacing: 6, // between an icon and its text
    padding: 12, // inside fields and rows
    warningColor: "#e03131", // low charge; readable on black and on light
    urgentColor: "#ff9e64" // a window that wants attention
});

// The rest is the settings window. Dark, like the island.
var background = "#0e0e10";
var panel = "#161619";
var field = "#222227";
var border = "#34343c";
var line = "#4b4b55";
var text = "#f2f2f2";
var dim = "#9d9da8";
var accent = "#7aa2f7";
var selected = "#2a3350";
var error = "#ff6b6b";

var titleSize = 22; // page title
var textSize = 14; // names, values, controls
var noteSize = 13; // secondary text: warnings, descriptions, section titles
var captionSize = 12; // help and paths
var tagSize = 11; // level tag

var cardRadius = 12;
var controlRadius = 8; // fields and buttons
var rowRadius = 6; // rows of the tree and of lists

var pageMargin = 24;
var narrowPageMargin = 14; // below 500 of width
var cardPadding = 14;
var gap = 16; // between cards and between the options inside one
var spacing = 12; // between the blocks of a page
var smallSpacing = 8; // between buttons side by side
var controlHeight = 32;
