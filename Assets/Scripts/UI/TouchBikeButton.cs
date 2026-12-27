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
    /// Tracks a held touch independently for each on-screen action.
    /// Pointer-up, pointer-exit and disable all release the action to avoid stuck input.
    /// </summary>
    public sealed class TouchBikeButton : MonoBehaviour,
        IPointerDownHandler, IPointerUpHandler, IPointerExitHandler
    {
        private static int _brakePointers;
        private static int _sprintPointers;

        public TouchBikeAction Action { get; set; }

        public static bool IsPressed(TouchBikeAction action)
        {
            return action == TouchBikeAction.Brake
                ? _brakePointers > 0
                : _sprintPointers > 0;
        }

        public void OnPointerDown(PointerEventData eventData)
        {
            ChangePointerCount(1);
        }

        public void OnPointerUp(PointerEventData eventData)
        {
            ChangePointerCount(-1);
        }

        public void OnPointerExit(PointerEventData eventData)
        {
            ChangePointerCount(-1);
        }

        private void OnDisable()
        {
            ChangePointerCount(-1);
        }

        private bool _isHeld;

        private void ChangePointerCount(int delta)
        {
            if (delta > 0 && _isHeld) return;
            if (delta < 0 && !_isHeld) return;

            _isHeld = delta > 0;
            if (Action == TouchBikeAction.Brake)
                _brakePointers = Mathf.Max(0, _brakePointers + delta);
            else
                _sprintPointers = Mathf.Max(0, _sprintPointers + delta);
        }
    }
}
