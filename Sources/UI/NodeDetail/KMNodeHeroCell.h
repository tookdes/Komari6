#import <UIKit/UIKit.h>
#import "KMKomariModels.h"
#import "KMProviderService.h"

@interface KMNodeHeroCell : UITableViewCell

@property (nonatomic, copy) void (^onBenchmarkTapped)(NSString *passMarkUrl);
@property (nonatomic, copy) void (^onProviderTapped)(void);

+ (CGFloat)heightForNode:(KMNodeInfo *)node
                  status:(KMNodeStatus *)status
            providerMeta:(KMNodeProviderMetadata *)meta;

- (void)configureWithNode:(KMNodeInfo *)node
                   status:(KMNodeStatus *)status
             todayTraffic:(KMNodeDailyTraffic *)todayTraffic
             providerMeta:(KMNodeProviderMetadata *)meta;

@end
