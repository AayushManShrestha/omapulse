import QtQuick
import qs.Commons

// One rounded section of the popup. In the Vice look it picks up a faint
// violet-to-pink wash and a sunset hairline along its top edge; on glass it
// is a frosted pane with light catching its top rim.
Rectangle {
  id: root

  required property QtObject look
  property real padding: Style.space(12)
  default property alias content: holder.data

  implicitHeight: holder.childrenRect.height + padding * 2
  radius: look.cardRadius
  border.width: 1
  border.color: look.cardBorder
  gradient: Gradient {
    GradientStop { position: 0; color: root.look.cardTop }
    GradientStop { position: 1; color: root.look.cardBottom }
  }

  Rectangle {
    visible: root.look.vice
    anchors.top: parent.top
    anchors.topMargin: 1
    anchors.horizontalCenter: parent.horizontalCenter
    width: parent.width - root.radius * 2
    height: 1
    opacity: 0.7
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: "transparent" }
      GradientStop { position: 0.2; color: root.look.sunsetTop }
      GradientStop { position: 0.5; color: root.look.sunsetMid }
      GradientStop { position: 0.8; color: root.look.sunsetLow }
      GradientStop { position: 1; color: "transparent" }
    }
  }

  // Specular rim: light catching the top edge of the glass.
  Rectangle {
    visible: root.look.glass
    anchors.top: parent.top
    anchors.topMargin: 1
    anchors.horizontalCenter: parent.horizontalCenter
    width: parent.width - root.radius
    height: 1
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: "transparent" }
      GradientStop { position: 0.25; color: Qt.rgba(1, 1, 1, 0.38) }
      GradientStop { position: 0.75; color: Qt.rgba(1, 1, 1, 0.38) }
      GradientStop { position: 1; color: "transparent" }
    }
  }

  Item {
    id: holder
    x: root.padding
    y: root.padding
    width: root.width - root.padding * 2
    height: childrenRect.height
  }
}
