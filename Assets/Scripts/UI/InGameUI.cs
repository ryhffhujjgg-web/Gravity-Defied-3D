using System.Threading.Tasks;
using Effects.TransitionCover;
using GameCycle;
using Gameplay;
using Misc;
using UnityEngine;
using UnityEngine.UI;
using UnityEngine.SceneManagement;

namespace UI
{
    public class InGameUI : MonoBehaviour
    {
        public GameObject JoystickObject;
        [SerializeField] private GameObject _endGameScreen;
        [SerializeField] private GameObject _pauseScreen;
        [SerializeField] private CanvasGroup _controlls;
        [SerializeField] private EndGameScreen endGameScreen;
        [SerializeField] private SceneTransitionCover _blackoutTransitionCover;
        private GameLoop _gameLoop;

        private void Awake()
        {
            _gameLoop = ServiceLocator.GameLoop;
            CreateMobileActionButtons();
            _gameLoop.IntroPhase.SubscribeAwaited(async () => { await AnimateControlsEnable();});
        }

        private void Start()
        {
            DisableControls();
            _gameLoop.Ended += ShowEndGameScreen;
            _endGameScreen.SetActive(false);
        }
        
        private void OnDisable()
        {
            _gameLoop.Ended -= ShowEndGameScreen;
        }

        private async void ShowEndGameScreen(LevelAchievements achievements)
        {
            _endGameScreen.SetActive(true);
            DisableControls();
            await endGameScreen.Show(achievements);
        }

        public void OnPauseButton()
        {
            ServiceLocator.Pause.PauseAll();
            DisableControls();
            DisplayPauseMenu();
        }
        
        public void OnUnpauseButton()
        {
            ServiceLocator.Pause.ContinueAll();
            EnableControls();
            HidePauseMenu();
        }

        public void OnRespawnButton()
        {
            ServiceLocator.Player.Die();
            OnUnpauseButton();
        }

        public async void OnMenuButton()
        {
            HidePauseMenu();
            await _blackoutTransitionCover.TransitionToState(SceneTransitionCover.State.Covered);
            SceneManager.LoadScene("MainMenu");
        }
        

        private void CreateMobileActionButtons()
        {
            if (!Application.isMobilePlatform || _controlls == null) return;

            RectTransform parent = _controlls.transform as RectTransform;
            if (parent == null) return;

            CreateMobileActionButton(parent, "BRAKE", TouchBikeAction.Brake,
                new Vector2(-76f, 76f), new Color(0.72f, 0.16f, 0.12f, 0.88f));
            CreateMobileActionButton(parent, "BOOST", TouchBikeAction.Sprint,
                new Vector2(-208f, 76f), new Color(0.12f, 0.42f, 0.68f, 0.88f));
        }

        private static void CreateMobileActionButton(RectTransform parent, string label,
            TouchBikeAction action, Vector2 anchoredPosition, Color color)
        {
            GameObject buttonObject = new GameObject(label + " Touch Control",
                typeof(RectTransform), typeof(CanvasRenderer), typeof(Image), typeof(TouchBikeButton));
            buttonObject.transform.SetParent(parent, false);

            RectTransform rect = buttonObject.GetComponent<RectTransform>();
            rect.anchorMin = new Vector2(1f, 0f);
            rect.anchorMax = new Vector2(1f, 0f);
            rect.pivot = new Vector2(1f, 0f);
            rect.anchoredPosition = anchoredPosition;
            rect.sizeDelta = new Vector2(116f, 116f);

            Image image = buttonObject.GetComponent<Image>();
            image.color = color;
            image.raycastTarget = true;

            TouchBikeButton touchButton = buttonObject.GetComponent<TouchBikeButton>();
            touchButton.Action = action;

            GameObject textObject = new GameObject("Label",
                typeof(RectTransform), typeof(CanvasRenderer), typeof(Text));
            textObject.transform.SetParent(buttonObject.transform, false);

            RectTransform textRect = textObject.GetComponent<RectTransform>();
            textRect.anchorMin = Vector2.zero;
            textRect.anchorMax = Vector2.one;
            textRect.offsetMin = Vector2.zero;
            textRect.offsetMax = Vector2.zero;

            Text text = textObject.GetComponent<Text>();
            text.text = label;
            text.alignment = TextAnchor.MiddleCenter;
            text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
            text.fontSize = 25;
            text.fontStyle = FontStyle.Bold;
            text.color = Color.white;
            text.raycastTarget = false;
        }

        private void HidePauseMenu()
        {
            _pauseScreen.SetActive(false);
        }

        private void DisplayPauseMenu()
        {
            _pauseScreen.SetActive(true);
        }

        private void EnableControls()
        {
            _controlls.alpha = 1f;
            _controlls.interactable = true;
            _controlls.blocksRaycasts = true;
        }

        private void DisableControls()
        {
            _controlls.alpha = 0f;
            _controlls.interactable = false;
            _controlls.blocksRaycasts = false;
        }
        
        private async Task AnimateControlsEnable()
        {
            AsyncExecutor asyncExecutor = new AsyncExecutor();

            _controlls.blocksRaycasts = true;
            await Task.Delay(1000);
            await asyncExecutor.EachFrame(1f, t =>
            {
                _controlls.alpha = t;
            }, EaseFunctions.InOutQuad);
            _controlls.interactable = true;
            
            asyncExecutor.Dispose();
        }
    }
}