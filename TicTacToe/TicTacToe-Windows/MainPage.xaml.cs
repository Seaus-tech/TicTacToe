using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace TicTacToe_Windows
{
	public sealed partial class MainPage : Page
	{
		private readonly GameEngine _engine = new();
		private bool _isInitialized;

		// Ultimate 9x9 state
		private readonly string[,] _ultBoards = new string[9, 9];
		private readonly string[] _ultMacro = new string[9];
		private string _ultTurn = "X";
		private int? _ultForcedBoard;
		private bool _ultOver;

		// Daily Puzzle state
		private int _puzzleIndex;
		private string[] _puzzleBoard = new string[9];
		private bool _puzzleSolved;

		// Tournament state
		private string? _semi1Winner;
		private string? _semi2Winner;

		private static readonly SolidColorBrush BrushX = new(Color.FromArgb(255, 255, 46, 84));
		private static readonly SolidColorBrush BrushO = new(Color.FromArgb(255, 0, 122, 255));
		private static readonly SolidColorBrush BrushCellBg = new(Color.FromArgb(32, 255, 255, 255));
		private static readonly SolidColorBrush BrushWinBg = new(Color.FromArgb(75, 52, 199, 89));
		private static readonly SolidColorBrush BrushBorder = new(Color.FromArgb(40, 255, 255, 255));

		public MainPage()
		{
			InitializeComponent();
			_isInitialized = true;
			BuildBossCampaign();
			ResetUltimate();
			LoadPuzzle(0);
			RefreshMainUI();
		}

		private void NavView_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
		{
			if (!_isInitialized || args.SelectedItem is not NavigationViewItem item) return;
			string tag = item.Tag?.ToString() ?? "play";

			PlaySection.Visibility = tag == "play" ? Visibility.Visible : Visibility.Collapsed;
			UltimateSection.Visibility = tag == "ultimate" ? Visibility.Visible : Visibility.Collapsed;
			PuzzleSection.Visibility = tag == "puzzle" ? Visibility.Visible : Visibility.Collapsed;
			CampaignSection.Visibility = tag == "campaign" ? Visibility.Visible : Visibility.Collapsed;
			TournamentSection.Visibility = tag == "tournament" ? Visibility.Visible : Visibility.Collapsed;
			OptionsSection.Visibility = tag == "options" ? Visibility.Visible : Visibility.Collapsed;
		}

		// MARK: - Classic & Mega Arena

		private void ConfigChanged(object sender, SelectionChangedEventArgs e)
		{
			if (!_isInitialized) return;
			_engine.ActiveBossId = null;
			StartConfiguredGame();
		}

		private void StartConfiguredGame()
		{
			var match = MatchCombo.SelectedIndex == 0 ? MatchMode.Bot : MatchMode.TwoPlayers;
			int dim = SizeCombo.SelectedIndex switch
			{
				1 => 4,
				2 => 5,
				3 => 8,
				4 => 12,
				5 => 15,
				_ => 3
			};
			var size = (BoardSize)dim;
			var mode = ModeCombo.SelectedIndex switch
			{
				1 => GameMode.GravityDrop,
				2 => GameMode.Inverse,
				3 => GameMode.QuantumFading,
				_ => GameMode.Classic
			};

			_engine.StartNewGame(size, mode, match);
			RefreshMainUI();
			TriggerBotIfNeeded();
		}

		private void NewGame_Click(object sender, RoutedEventArgs e)
		{
			_engine.ActiveBossId = null;
			StartConfiguredGame();
		}

		private void Undo_Click(object sender, RoutedEventArgs e)
		{
			_engine.Undo();
			if (_engine.Match == MatchMode.Bot && _engine.CurrentTurn == _engine.BotPiece && _engine.CanUndo)
				_engine.Undo();
			RefreshMainUI();
		}

		private async void Cell_Click(object sender, RoutedEventArgs e)
		{
			if (sender is not Button btn || btn.Tag is not int idx) return;
			if (_engine.Match == MatchMode.Bot && _engine.CurrentTurn == _engine.BotPiece) return;

			if (_engine.TryPlayCell(idx))
			{
				RefreshMainUI();
				await TriggerBotIfNeeded();
			}
		}

		private async Task TriggerBotIfNeeded()
		{
			if (_engine.IsGameOver || _engine.Match != MatchMode.Bot || _engine.CurrentTurn != _engine.BotPiece)
				return;

			await Task.Delay(240);
			int botMove = _engine.ChooseBotMove();
			if (botMove >= 0)
			{
				_engine.TryPlayCell(botMove);
				RefreshMainUI();
			}
		}

		private void RefreshMainUI()
		{
			StatusText.Text = _engine.StatusMessage;
			SubtitleText.Text = $"{_engine.Size.Label()} • {_engine.Mode}";
			UndoButton.IsEnabled = _engine.CanUndo;

			ScoreXText.Text = _engine.ScoreX.ToString();
			ScoreOText.Text = _engine.ScoreO.ToString();
			ScoreDrawText.Text = _engine.Draws.ToString();
			SidebarXText.Text = _engine.ScoreX.ToString();
			SidebarOText.Text = _engine.ScoreO.ToString();
			SidebarDrawText.Text = _engine.Draws.ToString();

			int n = _engine.Size.Dimension();
			BoardGrid.Children.Clear();
			BoardGrid.RowDefinitions.Clear();
			BoardGrid.ColumnDefinitions.Clear();

			for (int i = 0; i < n; i++)
			{
				BoardGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
				BoardGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
			}

			double fontSize = n switch { 3 => 34, 4 => 26, 5 => 20, 8 => 14, _ => 10 };
			double margin = n >= 8 ? 1.5 : 4;

			for (int i = 0; i < n * n; i++)
			{
				string piece = _engine.Board[i];
				bool isWin = _engine.WinningLine.Contains(i);

				var btn = new Button
				{
					Tag = i,
					Content = piece == "X" ? "✕" : (piece == "O" ? "○" : ""),
					FontSize = fontSize,
					FontWeight = FontWeights.Bold,
					Foreground = piece == "X" ? BrushX : BrushO,
					Background = isWin ? BrushWinBg : BrushCellBg,
					BorderBrush = BrushBorder,
					BorderThickness = new Thickness(1),
					CornerRadius = new CornerRadius(n >= 8 ? 4 : 12),
					HorizontalAlignment = HorizontalAlignment.Stretch,
					VerticalAlignment = VerticalAlignment.Stretch,
					Margin = new Thickness(margin),
					Padding = new Thickness(0)
				};
				btn.Click += Cell_Click;

				Grid.SetRow(btn, i / n);
				Grid.SetColumn(btn, i % n);
				BoardGrid.Children.Add(btn);
			}
		}

		// MARK: - Ultimate 9x9 Meta-Grid

		private void ResetUltimate_Click(object sender, RoutedEventArgs e) => ResetUltimate();

		private void ResetUltimate()
		{
			Array.Clear(_ultBoards, 0, _ultBoards.Length);
			Array.Clear(_ultMacro, 0, _ultMacro.Length);
			_ultTurn = "X";
			_ultForcedBoard = null;
			_ultOver = false;
			RefreshUltimateUI();
		}

		private void RefreshUltimateUI()
		{
			if (!_ultOver)
			{
				string target = _ultForcedBoard.HasValue ? $"Board #{_ultForcedBoard.Value + 1}" : "ANY open board";
				UltimateStatusText.Text = $"{_ultTurn}'s turn — Play in {target}!";
				UltimateStatusText.Foreground = _ultTurn == "X" ? BrushX : BrushO;
			}

			UltimateGrid.Children.Clear();
			UltimateGrid.RowDefinitions.Clear();
			UltimateGrid.ColumnDefinitions.Clear();
			for (int i = 0; i < 3; i++)
			{
				UltimateGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
				UltimateGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
			}

			for (int b = 0; b < 9; b++)
			{
				bool isTarget = !_ultOver && string.IsNullOrEmpty(_ultMacro[b]) && (!_ultForcedBoard.HasValue || _ultForcedBoard == b);
				var border = new Border
				{
					Margin = new Thickness(4),
					Padding = new Thickness(3),
					CornerRadius = new CornerRadius(10),
					Background = BrushCellBg,
					BorderThickness = new Thickness(isTarget ? 2 : 1),
					BorderBrush = isTarget ? (_ultTurn == "X" ? BrushX : BrushO) : BrushBorder
				};

				if (!string.IsNullOrEmpty(_ultMacro[b]))
				{
					border.Child = new TextBlock
					{
						Text = _ultMacro[b] == "X" ? "✕" : (_ultMacro[b] == "O" ? "○" : "="),
						FontSize = 48,
						FontWeight = FontWeights.Bold,
						Foreground = _ultMacro[b] == "X" ? BrushX : BrushO,
						HorizontalAlignment = HorizontalAlignment.Center,
						VerticalAlignment = VerticalAlignment.Center
					};
				}
				else
				{
					var mini = new Grid();
					for (int k = 0; k < 3; k++)
					{
						mini.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
						mini.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
					}
					for (int c = 0; c < 9; c++)
					{
						int boardIdx = b, cellIdx = c;
						string token = _ultBoards[b, c] ?? "";
						var btn = new Button
						{
							Content = token == "X" ? "✕" : (token == "O" ? "○" : ""),
							FontSize = 13,
							FontWeight = FontWeights.Bold,
							Foreground = token == "X" ? BrushX : BrushO,
							Background = BrushCellBg,
							Padding = new Thickness(0),
							Margin = new Thickness(1.5),
							HorizontalAlignment = HorizontalAlignment.Stretch,
							VerticalAlignment = VerticalAlignment.Stretch,
							IsEnabled = isTarget && string.IsNullOrEmpty(token)
						}; btn.Click += (_, _) => PlayUltimateCell(boardIdx, cellIdx);
						Grid.SetRow(btn, c / 3);
						Grid.SetColumn(btn, c % 3);
						mini.Children.Add(btn);
					}
					border.Child = mini;
				}
				Grid.SetRow(border, b / 3);
				Grid.SetColumn(border, b % 3);
				UltimateGrid.Children.Add(border);
			}
		}
		private void PlayUltimateCell(int b, int c)
		{
			_ultBoards[b, c] = _ultTurn;
			var sub = Enumerable.Range(0, 9).Select(i => _ultBoards[b, i] ?? "").ToArray();
			if (Check3x3Win(sub, _ultTurn)) _ultMacro[b] = _ultTurn;
			else if (sub.All(s => !string.IsNullOrEmpty(s))) _ultMacro[b] = "D";
			if (Check3x3Win(_ultMacro, _ultTurn))
			{
				_ultOver = true;
				UltimateStatusText.Text = $"{_ultTurn} conquers the Meta-Grid!";
			}
			else
			{
				_ultForcedBoard = string.IsNullOrEmpty(_ultMacro[c]) ? c : null;
				_ultTurn = _ultTurn == "X" ? "O" : "X";
			}
			RefreshUltimateUI();
		}
		private static bool Check3x3Win(string[] cells, string t)
		{
			int[][] lines =
			{
new[] { 0, 1, 2 }, new[] { 3, 4, 5 }, new[] { 6, 7, 8 },
new[] { 0, 3, 6 }, new[] { 1, 4, 7 }, new[] { 2, 5, 8 },
new[] { 0, 4, 8 }, new[] { 2, 4, 6 }
};
			return lines.Any(l => cells[l[0]] == t && cells[l[1]] == t && cells[l[2]] == t);
		}
		// MARK: - Daily Tactical Puzzle
		private void LoadPuzzle(int idx)
		{
			_puzzleIndex = idx % GameEngine.DailyPuzzles.Length;
			var p = GameEngine.DailyPuzzles[_puzzleIndex];
			_puzzleBoard = (string[])p.Board.Clone();
			_puzzleSolved = false;
			PuzzleTitleText.Text = p.Title;
			PuzzleObjectiveText.Text = p.Objective;
			PuzzleFeedbackText.Text = "";
			RefreshPuzzleUI();
		}
		private void ResetPuzzle_Click(object sender, RoutedEventArgs e) => LoadPuzzle(_puzzleIndex);
		private void NextPuzzle_Click(object sender, RoutedEventArgs e) => LoadPuzzle(_puzzleIndex + 1);
		private void RefreshPuzzleUI()
		{
			var p = GameEngine.DailyPuzzles[_puzzleIndex];
			PuzzleGrid.Children.Clear();
			PuzzleGrid.RowDefinitions.Clear();
			PuzzleGrid.ColumnDefinitions.Clear();
			for (int i = 0; i < 3; i++)
			{
				PuzzleGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
				PuzzleGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
			}
			for (int i = 0; i < 9; i++)
			{
				int cell = i;
				string token = _puzzleBoard[i];
				bool winCell = _puzzleSolved && p.WinningMoves.Contains(i);
				var btn = new Button
				{
					Content = token == "X" ? "✕" : (token == "O" ? "○" : ""),
					FontSize = 30,
					FontWeight = FontWeights.Bold,
					Foreground = token == "X" ? BrushX : BrushO,
					Background = winCell ? BrushWinBg : BrushCellBg,
					Margin = new Thickness(4),
					CornerRadius = new CornerRadius(12),
					HorizontalAlignment = HorizontalAlignment.Stretch,
					VerticalAlignment = VerticalAlignment.Stretch,
					IsEnabled = string.IsNullOrEmpty(token) && !_puzzleSolved
				}; btn.Click += (_, _) =>
				{
					_puzzleBoard[cell] = "X";
					if (p.WinningMoves.Contains(cell))
					{
						_puzzleSolved = true;
						PuzzleFeedbackText.Text = "Solved! " + p.Explanation;
					}
					else
					{
						PuzzleFeedbackText.Text = "Not quite — O escapes! Tap Reset Puzzle to retry.";
					}
					RefreshPuzzleUI();
				};
				Grid.SetRow(btn, i / 3);
				Grid.SetColumn(btn, i % 3);
				PuzzleGrid.Children.Add(btn);
			}
		}
		// MARK: - Boss Campaign
		private void BuildBossCampaign()
		{
			BossListPanel.Children.Clear();
			BossListPanel.Children.Add(new TextBlock
			{
				Text = "GRID MASTERS CAMPAIGN",
				FontSize = 22,
				FontWeight = FontWeights.Bold
			});
			foreach (var boss in GameEngine.Bosses)
			{
				var card = new Border
				{
					Background = BrushCellBg,
					BorderBrush = BrushBorder,
					BorderThickness = new Thickness(1),
					CornerRadius = new CornerRadius(16),
					Padding = new Thickness(16)
				};
				var grid = new Grid();
				grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
				grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
				var info = new StackPanel { Spacing = 4 };
				info.Children.Add(new TextBlock { Text = $"{boss.Name} • {boss.Title}", FontSize = 16, FontWeight = FontWeights.Bold });
				info.Children.Add(new TextBlock { Text = boss.Description, FontSize = 12, Opacity = 0.75 });
				var battleBtn = new Button
				{
					Content = "Battle",
					CornerRadius = new CornerRadius(16),
					VerticalAlignment = VerticalAlignment.Center
				};
				battleBtn.Click += (_, _) => LaunchBoss(boss);
				Grid.SetColumn(info, 0);
				Grid.SetColumn(battleBtn, 1);
				grid.Children.Add(info);
				grid.Children.Add(battleBtn);
				card.Child = grid;
				BossListPanel.Children.Add(card);
			}
		}
		private void LaunchBoss(GridBoss boss)
		{
			_engine.BotLevel = boss.BotLevel;
			_engine.HumanPiece = "X";
			_engine.ActiveBossId = boss.Id;
			_engine.StartNewGame(boss.Size, boss.Mode, MatchMode.Bot);
			NavView.SelectedItem = NavView.MenuItems[1];
			RefreshMainUI();
		}
		// MARK: - Tournament & Options
		private void Semi1P1_Click(object sender, RoutedEventArgs e) { _semi1Winner = P1Box.Text; UpdateBracket(); }
		private void Semi1P2_Click(object sender, RoutedEventArgs e) { _semi1Winner = P2Box.Text; UpdateBracket(); }
		private void Semi2P1_Click(object sender, RoutedEventArgs e) { _semi2Winner = P3Box.Text; UpdateBracket(); }
		private void Semi2P2_Click(object sender, RoutedEventArgs e) { _semi2Winner = P4Box.Text; UpdateBracket(); }
		private void Final1_Click(object sender, RoutedEventArgs e) { if (_semi1Winner != null) ChampionText.Text = "Champion: " + _semi1Winner; }
		private void Final2_Click(object sender, RoutedEventArgs e) { if (_semi2Winner != null) ChampionText.Text = "Champion: " + _semi2Winner; }
		private void UpdateBracket()
		{
			FinalMatchupText.Text = $"{_semi1Winner ?? "Winner Semi 1"} vs {_semi2Winner ?? "Winner Semi 2"}";
		}
		private void ResetBracket_Click(object sender, RoutedEventArgs e)
		{
			_semi1Winner = null;
			_semi2Winner = null;
			ChampionText.Text = "Living Room Championship";
			UpdateBracket();
		}
		private void Difficulty_Changed(object sender, SelectionChangedEventArgs e)
		{
			if (!_isInitialized) return;
			_engine.BotLevel = DifficultyCombo.SelectedIndex + 1;
		}
		private void Piece_Changed(object sender, SelectionChangedEventArgs e)
		{
			if (!_isInitialized) return;
			_engine.HumanPiece = HumanPieceCombo.SelectedIndex == 0 ? "X" : "O";
			StartConfiguredGame();
		}
		private void ResetScores_Click(object sender, RoutedEventArgs e)
		{
			_engine.ResetScores();
			RefreshMainUI();
		}
	}
}