import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mind_bloom/providers/rewards_provider.dart';
import 'package:mind_bloom/providers/user_provider.dart';
import 'package:mind_bloom/providers/audio_provider.dart';
import 'package:mind_bloom/constants/app_colors.dart';
import 'package:mind_bloom/generated/l10n/app_localizations.dart';

/// Écran des récompenses quotidiennes + quêtes
class DailyRewardsScreen extends StatefulWidget {
  const DailyRewardsScreen({super.key});

  @override
  State<DailyRewardsScreen> createState() => _DailyRewardsScreenState();
}

class _DailyRewardsScreenState extends State<DailyRewardsScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(l10n.dailyRewards),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Consumer<RewardsProvider>(
        builder: (context, rewardsProvider, child) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildStreakHeader(rewardsProvider, l10n),
                const SizedBox(height: 30),
                _buildDailyReward(rewardsProvider, l10n),
                const SizedBox(height: 24),
                _buildQuestsSection(rewardsProvider, l10n),
                const SizedBox(height: 20),
                _buildInfoSection(l10n),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStreakHeader(
      RewardsProvider rewardsProvider, AppLocalizations l10n) {
    final streak = rewardsProvider.dailyRewardStreak;
    final streakLabel =
        streak <= 1 ? l10n.dayCount(streak) : l10n.dayCountPlural(streak);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.1),
            AppColors.primary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            l10n.currentStreak,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            streakLabel,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (streak >= 7) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                l10n.perfectStreak,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDailyReward(
      RewardsProvider rewardsProvider, AppLocalizations l10n) {
    if (rewardsProvider.dailyRewardClaimed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey[300]!),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.check_circle,
              size: 48,
              color: AppColors.success,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.rewardClaimed,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.success,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.comeBackTomorrow,
              style: const TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.1),
            AppColors.secondary.withValues(alpha: 0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.card_giftcard,
            size: 48,
            color: AppColors.primary,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.todaysReward,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildRewardItem(Icons.monetization_on, AppColors.coins, '50+',
                  l10n.coins),
              _buildRewardItem(
                  Icons.diamond, AppColors.gems, '2+', l10n.gems),
            ],
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => _claimReward(rewardsProvider),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
            ),
            child: Text(
              l10n.claimReward.toUpperCase(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRewardItem(
      IconData icon, Color color, String amount, String label) {
    return Column(
      children: [
        Icon(icon, color: color, size: 32),
        const SizedBox(height: 4),
        Text(
          amount,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.grey[600],
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoSection(AppLocalizations l10n) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.howItWorks,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.blue,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.keepDailyStreakTip,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.blue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestsSection(
      RewardsProvider rewardsProvider, AppLocalizations l10n) {
    final quests = rewardsProvider.getAvailableQuests();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.dailyQuests,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),
        ...quests.map((quest) => _buildQuestCard(quest, rewardsProvider, l10n)),
      ],
    );
  }

  (String name, String description) _questLabels(
      String id, AppLocalizations l10n) {
    switch (id) {
      case 'play_levels':
        return (l10n.questPlayLevels, l10n.questPlayLevelsDesc);
      case 'collect_coins':
        return (l10n.questCollectCoins, l10n.questCollectCoinsDesc);
      case 'use_powerups':
        return (l10n.questUseBoosters, l10n.questUseBoostersDesc);
      case 'complete_world':
        return (l10n.questCompleteWorld, l10n.questCompleteWorldDesc);
      default:
        return (id, id);
    }
  }

  Widget _buildQuestCard(Map<String, dynamic> quest,
      RewardsProvider rewardsProvider, AppLocalizations l10n) {
    final progress = quest['progress'] as int;
    final target = quest['target'] as int;
    final completed = quest['completed'] as bool;
    final claimed = quest['claimed'] as bool;
    final reward = quest['reward'] as Map;
    final ratio = target == 0 ? 0.0 : (progress / target).clamp(0.0, 1.0);
    final labels = _questLabels(quest['id'] as String, l10n);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: completed
              ? AppColors.success.withValues(alpha: 0.5)
              : Colors.grey.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  labels.$1,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '$progress/$target',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            labels.$2,
            style: TextStyle(color: Colors.grey[600], fontSize: 13),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: ratio,
            backgroundColor: Colors.grey.withValues(alpha: 0.15),
            color: completed ? AppColors.success : AppColors.primary,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '+${reward['coins']} ${l10n.coins} · +${reward['gems']} ${l10n.gems}',
                style: const TextStyle(fontSize: 12),
              ),
              const Spacer(),
              if (claimed)
                Text(
                  l10n.questClaimed,
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontWeight: FontWeight.w500,
                  ),
                )
              else if (completed)
                TextButton(
                  onPressed: () =>
                      _claimQuest(quest['id'] as String, rewardsProvider),
                  child: Text(l10n.claimReward),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _claimQuest(
      String questId, RewardsProvider rewardsProvider) async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    try {
      final reward = await rewardsProvider.claimQuestReward(questId);
      await userProvider.addCoins(reward['coins'] ?? 0);
      await userProvider.addGems(reward['gems'] ?? 0);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.questClaimSuccess(
              reward['coins'] ?? 0,
              reward['gems'] ?? 0,
            ),
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.claim_error),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _claimReward(RewardsProvider rewardsProvider) async {
    final audioProvider = Provider.of<AudioProvider>(context, listen: false);
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;

    audioProvider.playButtonClick();

    try {
      final reward = await rewardsProvider.claimDailyReward();

      if (reward.isNotEmpty) {
        await userProvider.addCoins(reward['coins'] ?? 0);
        await userProvider.addGems(reward['gems'] ?? 0);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                l10n.dailyClaimSuccess(
                  reward['coins'] ?? 0,
                  reward['gems'] ?? 0,
                ),
              ),
              backgroundColor: AppColors.success,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.claim_error),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
