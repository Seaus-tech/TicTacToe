using System;
using System.Collections;
using System.Collections.Generic;
using System.Linq;

namespace TicTacToe_Windows
{
	public enum MatchMode { Bot, TwoPlayers }

	public enum GameMode
	{
		Classic,
		GravityDrop,
		Inverse,
		QuantumFading
	}

	public enum BoardSize
	{
		Three = 3,
		Four = 4,
		Five = 5,
		Eight = 8,
		Twelve = 12,
		Fifteen = 15
	}

	public static class BoardSizeExtensions
	{
		public static int Dimension(this BoardSize size) => (int)size;

		public static int WinLength(this BoardSize size) => size switch
		{
			BoardSize.Three => 3,
			BoardSize.Four => 4,
			BoardSize.Five => 5,
			BoardSize.Eight => 8,
			BoardSize.Twelve or BoardSize.Fifteen => 5,
			_ => 3
		};

		public static string Label(this BoardSize size) => $"{(int)size}×{(int)size} ({size.WinLength()} in a row)";
	}

	public record DailyPuzzle(
		int Id,
		string Title,
		string Objective,
		string[] Board,
		int[] WinningMoves,
		string Explanation
	);

	public record GridBoss(
		int Id,
		string Name,
		string Title,
		BoardSize Size,
		GameMode Mode,
		int BotLevel,
		string Description
	);

	public class GameEngine
	{
		public string[] Board { get; private set; } = new string[9];
		public BoardSize Size { get; private set; } = BoardSize.Three;
		public GameMode Mode { get; private set; } = GameMode.Classic;
		public MatchMode Match { get; private set; } = MatchMode.Bot;

		public string CurrentTurn { get; private set; } = "X";
		public string HumanPiece { get; set; } = "X";
		public string BotPiece => HumanPiece == "X" ? "O" : "X";
		public int BotLevel { get; set; } = 3;

		public bool IsGameOver { get; private set; }
		public string? Winner { get; private set; }
		public string StatusMessage { get; private set; } = "Your turn";
		public HashSet<int> WinningLine { get; private set; } = new();

		public int ScoreX { get; private set; }
		public int ScoreO { get; private set; }
		public int Draws { get; private set; }
		public int WinStreak { get; private set; }
		public int? ActiveBossId { get; set; }
		public HashSet<int> DefeatedBossIds { get; } = new();

		private readonly List<int> _moveHistory = new();
		private readonly Stack<string[]> _undoStack = new();
		private readonly Random _rng = new();

		public static readonly DailyPuzzle[] DailyPuzzles =
		{
			new(0, "The Corner Triangle Fork", "X to move — Create an unstoppable two-way threat in 1 move.",
				new[] { "X", "O", "", "", "X", "O", "", "", "" }, new[] { 6 },
				"Row 3, Col 1 threatens both Column 1 and the diagonal at the same time!"),
			new(1, "Center-Edge Squeeze", "X to move — Claim the key square that completes the diagonal.",
				new[] { "X", "", "O", "", "", "", "O", "", "X" }, new[] { 4 },
				"Row 2, Col 2 completes the main diagonal immediately!"),
			new(2, "Double-Row Trap", "X to move — Place X so O cannot block both threats.",
				new[] { "", "X", "O", "X", "X", "O", "O", "", "" }, new[] { 7 },
				"Row 3, Col 2 threatens Column 2 and forces O into a losing block."),
			new(3, "Diagonal Counter-Strike", "X to move — Block O’s threat while creating your own.",
				new[] { "O", "O", "", "", "X", "", "X", "", "" }, new[] { 2 },
				"Row 1, Col 3 blocks O’s top row AND wins the diagonal in one move!")
		};

		public static readonly GridBoss[] Bosses =
		{
			new(1, "Vector-01", "Academy Sentry", BoardSize.Three, GameMode.Classic, 1, "Classic 3×3 warm-up match."),
			new(2, "Prism-X", "Gravity Warden", BoardSize.Four, GameMode.GravityDrop, 2, "4×4 Gravity Drop — pieces fall to the floor."),
			new(3, "Mirage", "Quantum Phantom", BoardSize.Three, GameMode.QuantumFading, 3, "3×3 Quantum Fading — oldest pieces vanish."),
			new(4, "Paradox", "Reverse Architect", BoardSize.Four, GameMode.Inverse, 3, "4×4 Inverse — making 4 in a row loses!"),
			new(5, "Titan-8", "Sector Commander", BoardSize.Eight, GameMode.Classic, 4, "8×8 Full-Line tactical endurance battle."),
			new(6, "APEX-OMEGA", "Gomoku Grandmaster", BoardSize.Fifteen, GameMode.Classic, 5, "15×15 5-in-a-row final championship.")
		};

		public GameEngine()
		{
			StartNewGame(BoardSize.Three, GameMode.Classic, MatchMode.Bot);
		}

		public void StartNewGame(BoardSize size, GameMode mode, MatchMode match)
		{
			Size = size;
			Mode = mode;
			Match = match;
			int count = size.Dimension() * size.Dimension();
			Board = Enumerable.Repeat("", count).ToArray();
			CurrentTurn = "X";
			IsGameOver = false;
			Winner = null;
			WinningLine.Clear();
			_moveHistory.Clear();
			_undoStack.Clear();
			UpdateTurnStatus();
		}

		public void ResetScores()
		{
			ScoreX = 0;
			ScoreO = 0;
			Draws = 0;
			WinStreak = 0;
		}

		public bool CanUndo => _undoStack.Count > 0 && !IsGameOver;

		public void Undo()
		{
			if (!CanUndo) return;
			Board = _undoStack.Pop();
			if (_moveHistory.Count > 0) _moveHistory.RemoveAt(_moveHistory.Count - 1);
			CurrentTurn = CurrentTurn == "X" ? "O" : "X";
			UpdateTurnStatus();
		}

		public bool TryPlayCell(int index)
		{
			if (IsGameOver || index < 0 || index >= Board.Length) return false;

			int targetIndex = index;
			if (Mode == GameMode.GravityDrop)
			{
				int landing = GetGravityLandingIndex(index, Board, Size);
				if (landing < 0) return false;
				targetIndex = landing;
			}
			else if (!string.IsNullOrEmpty(Board[targetIndex]))
			{
				return false;
			}

			_undoStack.Push((string[])Board.Clone());

			// Quantum Fading: max 3 pieces per player on 3x3 (or dimension pieces on larger boards)
			if (Mode == GameMode.QuantumFading)
			{
				int maxPieces = Size.Dimension();
				var playerMoves = _moveHistory.Where(i => Board[i] == CurrentTurn).ToList();
				if (playerMoves.Count >= maxPieces)
				{
					int oldest = playerMoves[0];
					Board[oldest] = "";
					_moveHistory.Remove(oldest);
				}
			}

			Board[targetIndex] = CurrentTurn;
			_moveHistory.Add(targetIndex);

			EvaluateBoardState(CurrentTurn);
			return true;
		}

		public int ChooseBotMove()
		{
			var candidates = GetLegalMoves(Board, Size, Mode);
			if (candidates.Count == 0) return -1;
			if (candidates.Count == 1) return candidates[0];

			// Level 1: Mostly random with 25% immediate block
			if (BotLevel <= 1)
			{
				if (_rng.Next(1, 101) <= 25)
				{
					foreach (int idx in candidates)
					{
						var copy = (string[])Board.Clone();
						copy[idx] = HumanPiece;
						if (DidWin(copy, Size, Mode, HumanPiece)) return idx;
					}
				}
				return candidates[_rng.Next(candidates.Count)];
			}

			int maxDepth = BotLevel switch
			{
				2 => 2,
				3 => 4,
				4 => 5,
				_ => (Size == BoardSize.Three && Mode == GameMode.Classic) ? 9 : 5
			};

			var ranked = RankMoves(candidates, maxDepth);
			if (ranked.Count == 0) return candidates[_rng.Next(candidates.Count)];

			var top = ranked[0];
			if (top.IsImmediateWin) return top.Index;

			if (BotLevel == 2 && _rng.Next(1, 101) <= 45)
				return candidates[_rng.Next(candidates.Count)];

			if (BotLevel == 3 && ranked.Count >= 2 && _rng.Next(1, 101) <= 25)
				return ranked[_rng.Next(Math.Min(3, ranked.Count))].Index;

			if (BotLevel == 4 && ranked.Count >= 2 && _rng.Next(1, 101) <= 15)
				return ranked[1].Index;

			if (BotLevel >= 5 && ranked.Count >= 2 && !top.IsForcedDefense && _rng.Next(1, 101) <= 12)
				return ranked[1].Index;

			return top.Index;
		}

		private void EvaluateBoardState(string lastToken)
		{
			var line = FindWinningLine(Board, Size);
			if (line != null)
			{
				IsGameOver = true;
				string other = lastToken == "X" ? "O" : "X";
				Winner = Mode == GameMode.Inverse ? other : lastToken;
				WinningLine = new HashSet<int>(line);

				if (Winner == "X") ScoreX++;
				else ScoreO++;

				if (Match == MatchMode.Bot)
				{
					if (Winner == HumanPiece)
					{
						WinStreak++;
						if (ActiveBossId.HasValue) DefeatedBossIds.Add(ActiveBossId.Value);
					}
					else
					{
						WinStreak = 0;
					}
				}

				StatusMessage = Match == MatchMode.Bot
					? (Winner == HumanPiece ? "You win!" : "Bot wins!")
: $"Player {Winner} wins!";
				return;
			}
			if (GetLegalMoves(Board, Size, Mode).Count == 0)
			{
				IsGameOver = true;
				Winner = "Draw";
				Draws++;
				StatusMessage = "It's a draw!";
				return;
			}
			CurrentTurn = CurrentTurn == "X" ? "O" : "X";
			UpdateTurnStatus();
		}
		private void UpdateTurnStatus()
		{
			if (Match == MatchMode.Bot)
				StatusMessage = CurrentTurn == HumanPiece ? "Your turn" : "Bot thinking...";
			else
				StatusMessage = $"Player {CurrentTurn}'s turn";
		}
		private record ScoredMove(int Index, int Score, bool IsImmediateWin, bool IsForcedDefense);
		private List<ScoredMove> RankMoves(List<int> candidates, int maxDepth)
		{
			int n = Size.Dimension();
			int center = (n / 2) * n + (n / 2);
			var corners = new HashSet<int> { 0, n - 1, (n - 1) * n, n * n - 1 };
			var focused = FilterActiveZone(candidates, Board, n);
			var results = new List<ScoredMove>();
			foreach (int idx in focused)
			{
				var nextBoard = (string[])Board.Clone();
				nextBoard[idx] = BotPiece;
				if (DidWin(nextBoard, Size, Mode, BotPiece))
				{
					results.Add(new ScoredMove(idx, 100_000, true, false));
					continue;
				}
				var humanTest = (string[])Board.Clone();
				humanTest[idx] = HumanPiece;
				bool blocksHuman = DidWin(humanTest, Size, Mode, HumanPiece);
				int score = AlphaBeta(nextBoard, maxDepth - 1, -90_000, 90_000, false);
				if (idx == center) score += 14;
				else if (corners.Contains(idx)) score += 8;
				if (blocksHuman) score += 45;
				results.Add(new ScoredMove(idx, score, false, blocksHuman));
			}
			return results.OrderByDescending(r => r.Score).ToList();
		}
		private int AlphaBeta(string[] board, int depth, int alpha, int beta, bool isBotTurn)
		{
			if (DidWin(board, Size, Mode, BotPiece)) return 10_000 + depth * 100;
			if (DidWin(board, Size, Mode, HumanPiece)) return -10_000 - depth * 100;
			var moves = GetLegalMoves(board, Size, Mode);
			if (moves.Count == 0 || depth <= 0)
				return EvaluateHeuristic(board);
			var focused = FilterActiveZone(moves, board, Size.Dimension());
			if (isBotTurn)
			{
				int best = -90_000;
				foreach (int idx in focused)
				{
					board[idx] = BotPiece;
					int val = AlphaBeta(board, depth - 1, alpha, beta, false);
					board[idx] = "";
					best = Math.Max(best, val);
					alpha = Math.Max(alpha, val);
					if (beta <= alpha) break;
				}
				return best;
			}
			else
			{
				int best = 90_000;
				foreach (int idx in focused)
				{
					board[idx] = HumanPiece;
					int val = AlphaBeta(board, depth - 1, alpha, beta, true);
					board[idx] = "";
					best = Math.Min(best, val);
					beta = Math.Min(beta, val);
					if (beta <= alpha) break;
				}
				return best;
			}
		}
		private int EvaluateHeuristic(string[] board)
		{
			int n = Size.Dimension();
			int target = Size.WinLength();
			int sign = Mode == GameMode.Inverse ? -1 : 1;
			int total = 0;
			(int dr, int dc)[] dirs = { (0, 1), (1, 0), (1, 1), (1, -1) };
			for (int r = 0; r < n; r++)
			{
				for (int c = 0; c < n; c++)
				{
					foreach (var (dr, dc) in dirs)
					{
						int botCount = 0, humanCount = 0;
						bool valid = true;
						for (int step = 0; step < target; step++)
						{
							int nr = r + dr * step, nc = c + dc * step;
							if (nr < 0 || nr >= n || nc < 0 || nc >= n) { valid = false; break; }
							string cell = board[nr * n + nc];
							if (cell == BotPiece) botCount++;
							else if (cell == HumanPiece) humanCount++;
						}
						if (!valid) continue;
						if (botCount > 0 && humanCount == 0) total += botCount * botCount * 12;
						else if (humanCount > 0 && botCount == 0) total -= humanCount * humanCount * 14;
					}
				}
			}
			return total * sign;
		}
		private static List<int> GetLegalMoves(string[] board, BoardSize size, GameMode mode)
		{
			int n = size.Dimension();
			var moves = new List<int>();
			if (mode == GameMode.GravityDrop)
			{
				for (int col = 0; col < n; col++)
				{
					int landing = GetGravityLandingIndex(col, board, size);
					if (landing >= 0) moves.Add(landing);
				}
				return moves;
			}
			for (int i = 0; i < board.Length; i++)
				if (string.IsNullOrEmpty(board[i])) moves.Add(i);
			return moves;
		}
		private static int GetGravityLandingIndex(int tappedIndex, string[] board, BoardSize size)
		{
			int n = size.Dimension();
			int col = tappedIndex % n;
			for (int row = n - 1; row >= 0; row--)
			{
				int idx = row * n + col;
				if (string.IsNullOrEmpty(board[idx])) return idx;
			}
			return -1;
		}
		private static List<int> FilterActiveZone(List<int> candidates, string[] board, int n)
		{
			if (n < 8) return candidates;
			var occupied = new List<int>();
			for (int i = 0; i < board.Length; i++)
				if (!string.IsNullOrEmpty(board[i])) occupied.Add(i);
			if (occupied.Count == 0)
			{
				int mid = (n / 2) * n + (n / 2);
				return candidates.Contains(mid) ? new List<int> { mid } : candidates.Take(6).ToList();
			}
			var near = candidates.Where(idx =>
			{
				int r = idx / n, c = idx % n;
				return occupied.Any(occ => Math.Abs((occ / n) - r) <= 2 && Math.Abs((occ % n) - c) <= 2);
			}).ToList();
			return near.Count == 0 ? candidates.Take(12).ToList() : near.Take(18).ToList();
		}
		private static bool DidWin(string[] board, BoardSize size, GameMode mode, string lastToken)
		{
			string targetToken = mode == GameMode.Inverse ? (lastToken == "X" ? "O" : "X") : lastToken;
			return HasLine(board, size, targetToken);
		}
		private static bool HasLine(string[] board, BoardSize size, string token)
		{
			int n = size.Dimension();
			int target = size.WinLength();
			(int dr, int dc)[] dirs = { (0, 1), (1, 0), (1, 1), (1, -1) };
			for (int r = 0; r < n; r++)
			{
				for (int c = 0; c < n; c++)
				{
					if (board[r * n + c] != token) continue;
					foreach (var (dr, dc) in dirs)
					{
						int count = 0;
						for (int step = 0; step < target; step++)
						{
							int nr = r + dr * step, nc = c + dc * step;
							if (nr < 0 || nr >= n || nc < 0 || nc >= n || board[nr * n + nc] != token) break;
							count++;
						}
						if (count == target) return true;
					}
				}
			}
			return false;
		}
		private static int[]? FindWinningLine(string[] board, BoardSize size)
		{
			int n = size.Dimension();
			int target = size.WinLength();
			(int dr, int dc)[] dirs = { (0, 1), (1, 0), (1, 1), (1, -1) };
			for (int r = 0; r < n; r++)
			{
				for (int c = 0; c < n; c++)
				{
					string token = board[r * n + c];
					if (string.IsNullOrEmpty(token)) continue;
					foreach (var (dr, dc) in dirs)
					{
						var line = new int[target];
						bool matched = true;
						for (int step = 0; step < target; step++)
						{
							int nr = r + dr * step, nc = c + dc * step;
							if (nr < 0 || nr >= n || nc < 0 || nc >= n || board[nr * n + nc] != token)
							{
								matched = false;
								break;
							}
							line[step] = nr * n + nc;
						}
						if (matched) return line;
					}
				}
			}
			return null;
		}
	}
}