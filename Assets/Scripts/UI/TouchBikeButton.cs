using System.Collections.Generic;
using UnityEngine;
using UnityEngine.EventSystems;

namespace UI
{
    public enum TouchBikeAction
    {
        Brake,
        Sprint
    }

    /// <summary>
    /// Tracks held pointers independently for each on-screen action.
    /// All active pointers are released when the control is disabled.
    /// </summary>
    public sealed class TouchBikeButton : MonoBehaviour,
        IPointerDownHandler, IPointerUpHandler, IPointerExitHandler
    {
        private static int _brakePointers;
        private static int _sprintPointers;
        private readonly HashSet<int> _activePointers = new HashSet<int>();

        public TouchBikeAction Action { get; set; }

        public static bool IsPressed(TouchBikeAction action)
        {
            return action == TouchBikeAction.Brake
                ? _brakePointers > 0
                : _sprintPointers > 0;
        }

        public void OnPointerDown(PointerEventData eventData)
        {
            if (_activePointers.Add(eventData.pointerId))
                ChangePointerCount(1);
        }

        public void OnPointerUp(PointerEventData eventData)
        {
            ReleasePointer(eventData.pointerId);
        }

        public void OnPointerExit(PointerEventData eventData)
        {
            ReleasePointer(eventData.pointerId);
        }

        private void OnDisable()
        {
            if (_activePointers.Count == 0) return;

            ChangePointerCount(-_activePointers.Count);
            _activePointers.Clear();
        }

        private void ReleasePointer(int pointerId)
        {
            if (_activePointers.Remove(pointerId))
                ChangePointerCount(-1);
        }

        private void ChangePointerCount(int delta)
        {
            if (Action == TouchBikeAction.Brake)
                _brakePointers = Mathf.Max(0, _brakePointers + delta);
            else
                _sprintPointers = Mathf.Max(0, _sprintPointers + delta);
        }
    }
}
