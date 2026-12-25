#import "KMGroupedTableViewController.h"
#import "KMTheme.h"

@interface KMGroupedTableViewController ()
@property (nonatomic, assign) CGFloat lastLayoutWidth;
@end

@implementation KMGroupedTableViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[KMTheme current] applyToNavigationBar:self.navigationController.navigationBar];
    [[KMTheme current] applyTableViewStyle:self.tableView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (fabs(w - _lastLayoutWidth) > 0.5f) {
        _lastLayoutWidth = w;
        [self.tableView reloadData];
    }
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    (void)indexPath;
    [[KMTheme current] willDisplayGroupedCell:cell];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (![self respondsToSelector:@selector(tableView:titleForHeaderInSection:)]) return nil;
    NSString *title = [self tableView:tableView titleForHeaderInSection:section];
    return [[KMTheme current] groupedHeaderViewForTableView:tableView title:title height:NULL];
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (![KMTheme current].isDark) return UITableViewAutomaticDimension;
    if (![self respondsToSelector:@selector(tableView:titleForHeaderInSection:)]) return UITableViewAutomaticDimension;
    NSString *title = [self tableView:tableView titleForHeaderInSection:section];
    CGFloat h = UITableViewAutomaticDimension;
    [[KMTheme current] groupedHeaderViewForTableView:tableView title:title height:&h];
    return h;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    if (![self respondsToSelector:@selector(tableView:titleForFooterInSection:)]) return nil;
    NSString *title = [self tableView:tableView titleForFooterInSection:section];
    return [[KMTheme current] groupedFooterViewForTableView:tableView title:title height:NULL];
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    if (![KMTheme current].isDark) return UITableViewAutomaticDimension;
    if (![self respondsToSelector:@selector(tableView:titleForFooterInSection:)]) return UITableViewAutomaticDimension;
    NSString *title = [self tableView:tableView titleForFooterInSection:section];
    CGFloat h = UITableViewAutomaticDimension;
    [[KMTheme current] groupedFooterViewForTableView:tableView title:title height:&h];
    return h;
}

@end
