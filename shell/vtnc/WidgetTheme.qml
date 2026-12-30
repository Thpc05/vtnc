import QtQuick
import "common/Theme.js" as Theme

// Hands the widgets their part of the theme. Group creates it apart, so an error
// in Theme.js leaves the widgets without a theme instead of the shell closed.
QtObject {
    readonly property var values: Theme.widget
}
