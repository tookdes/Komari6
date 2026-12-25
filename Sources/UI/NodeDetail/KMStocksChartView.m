#import "KMStocksChartView.h"
#import "KMTheme.h"
#import "KMCompat.h"
#include <math.h>

@implementation KMChartSeriesPoint
@end

@implementation KMChartSeries
@end

@interface KMStocksChartView ()
@property (nonatomic, assign) BOOL trackingTouch;
@property (nonatomic, assign) CGFloat touchX;
@end

@implementation KMStocksChartView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.multipleTouchEnabled = NO;
    }
    return self;
}

- (BOOL)isTrackingTouch {
    return _trackingTouch;
}

- (void)setSeriesList:(NSArray *)seriesList {
    _seriesList = seriesList;
    [self setNeedsDisplay];
}

- (void)computeBoundsMinY:(double *)outMinY maxY:(double *)outMaxY minT:(NSTimeInterval *)outMinT maxT:(NSTimeInterval *)outMaxT {
    double minY = INFINITY, maxY = -INFINITY;
    NSTimeInterval minT = self.minTime > 0 ? self.minTime : INFINITY;
    NSTimeInterval maxT = self.maxTime > 0 ? self.maxTime : -INFINITY;

    for (KMChartSeries *s in self.seriesList) {
        for (KMChartSeriesPoint *p in s.points) {
            if (self.minTime <= 0 && p.time < minT) minT = p.time;
            if (self.maxTime <= 0 && p.time > maxT) maxT = p.time;
            if (p.valid && isfinite(p.value)) {
                if (p.value < minY) minY = p.value;
                if (p.value > maxY) maxY = p.value;
            }
        }
    }

    if (!isfinite(minY) || !isfinite(maxY)) {
        minY = 0.0;
        maxY = 100.0;
    }
    if (self.hasForcedMinY) minY = self.forcedMinY;
    if (self.hasForcedMaxY) maxY = self.forcedMaxY;
    if (maxY <= minY) maxY = minY + 1.0;

    if (!isfinite(minT) || !isfinite(maxT) || maxT <= minT) {
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        minT = now - 3600.0;
        maxT = now;
    }

    *outMinY = minY;
    *outMaxY = maxY;
    *outMinT = minT;
    *outMaxT = maxT;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    KMTheme *theme = [KMTheme current];

    // Outer embossed housing around dark Stocks glass canvas
    [KMTheme drawEmbossedPanelInRect:self.bounds context:ctx theme:theme radius:10.0f];

    CGFloat pad = 10.0f;
    // Header title + inline legend
    UIFont *titleFont = [KMTheme boldFont:13.0f];
    [theme.textPrimary setFill];
    [self.titleText drawInRect:CGRectMake(pad + 2.0f, pad - 1.0f, self.bounds.size.width * 0.55f, 17.0f)
                      withFont:titleFont lineBreakMode:NSLineBreakByTruncatingTail];

    if (self.subtitleText.length > 0) {
        [theme.textSecondary setFill];
        [self.subtitleText drawInRect:CGRectMake(self.bounds.size.width * 0.45f, pad, self.bounds.size.width * 0.55f - pad - 2.0f, 15.0f)
                             withFont:[KMTheme monoBoldFont:11.0f]
                        lineBreakMode:NSLineBreakByTruncatingTail
                            alignment:NSTextAlignmentRight];
    }

    // Series legend pills below header if >1 series
    CGFloat plotTop = pad + 21.0f;
    if (self.seriesList.count > 1) {
        CGFloat lx = pad + 2.0f;
        for (KMChartSeries *s in self.seriesList) {
            if (lx > self.bounds.size.width - 60.0f) break;
            [s.color setFill];
            CGContextFillEllipseInRect(ctx, CGRectMake(lx, plotTop + 3.0f, 7.0f, 7.0f));
            [theme.textSecondary setFill];
            CGSize ns = [s.name sizeWithFont:[KMTheme regularFont:10.0f]];
            [s.name drawInRect:CGRectMake(lx + 10.0f, plotTop, MIN(82.0f, ns.width + 4.0f), 14.0f)
                      withFont:[KMTheme regularFont:10.0f] lineBreakMode:NSLineBreakByTruncatingTail];
            lx += MIN(82.0f, ns.width + 4.0f) + 16.0f;
        }
        plotTop += 16.0f;
    }

    // Dark Apple Stocks.app glass plot cavity
    CGRect cavity = CGRectMake(pad, plotTop, self.bounds.size.width - pad * 2.0f, self.bounds.size.height - plotTop - 22.0f);
    if (cavity.size.width <= 40 || cavity.size.height <= 30) return;

    UIBezierPath *cavPath = [UIBezierPath bezierPathWithRoundedRect:cavity cornerRadius:6.0f];
    [[UIColor colorWithRed:0.08f green:0.11f blue:0.15f alpha:1.0f] setFill];
    [cavPath fill];
    [[UIColor colorWithWhite:1.0f alpha:0.12f] setStroke];
    cavPath.lineWidth = 0.8f;
    [cavPath stroke];

    double minY = 0, maxY = 100;
    NSTimeInterval minT = 0, maxT = 1;
    [self computeBoundsMinY:&minY maxY:&maxY minT:&minT maxT:&maxT];
    double spanY = maxY - minY;
    NSTimeInterval spanT = maxT - minT;

    CGRect plot = CGRectInset(cavity, 6.0f, 10.0f);
    plot.size.width -= 42.0f; // Reserve right side for Y-axis labels inside glass
    plot.origin.x += 2.0f;

    // 4 dashed horizontal gridlines + Y labels on right edge
    CGContextSaveGState(ctx);
    CGFloat dash[] = {3.0f, 3.0f};
    CGContextSetLineDash(ctx, 0, dash, 2);
    CGContextSetLineWidth(ctx, 0.7f);
    for (int i = 0; i <= 3; i++) {
        CGFloat frac = (CGFloat)i / 3.0f;
        CGFloat gy = plot.origin.y + frac * plot.size.height;
        [[UIColor colorWithWhite:1.0f alpha:0.12f] setStroke];
        CGContextMoveToPoint(ctx, plot.origin.x, gy);
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(cavity) - 6.0f, gy);
        CGContextStrokePath(ctx);

        double val = maxY - frac * spanY;
        NSString *ylbl = self.valueFormatter ? self.valueFormatter(val) : [NSString stringWithFormat:@"%.1f", val];
        [[UIColor colorWithWhite:0.74f alpha:0.9f] setFill];
        [ylbl drawInRect:CGRectMake(CGRectGetMaxX(plot) + 4.0f, gy - 7.0f, 40.0f, 13.0f)
                withFont:[KMTheme monoFont:9.0f]
           lineBreakMode:NSLineBreakByTruncatingTail
               alignment:NSTextAlignmentRight];
    }
    CGContextRestoreGState(ctx);

    // Draw each series inside clipped plot cavity
    CGContextSaveGState(ctx);
    [cavPath addClip];

    BOOL hasAnyValid = NO;
    for (KMChartSeries *s in self.seriesList) {
        if (s.points.count == 0) continue;

        // Split into contiguous valid segments
        NSMutableArray *segments = [NSMutableArray array];
        NSMutableArray *curr = [NSMutableArray array];
        for (KMChartSeriesPoint *p in s.points) {
            if (p.valid && isfinite(p.value)) {
                hasAnyValid = YES;
                [curr addObject:p];
            } else if (curr.count > 0) {
                [segments addObject:curr];
                curr = [NSMutableArray array];
            }
        }
        if (curr.count > 0) [segments addObject:curr];

        for (NSArray *seg in segments) {
            if (seg.count == 1) {
                KMChartSeriesPoint *pt = seg[0];
                CGFloat px = plot.origin.x + (CGFloat)((pt.time - minT) / spanT) * plot.size.width;
                CGFloat py = CGRectGetMaxY(plot) - (CGFloat)((pt.value - minY) / spanY) * plot.size.height;
                [s.color setFill];
                CGContextFillEllipseInRect(ctx, CGRectMake(px - 2.0f, py - 2.0f, 4.0f, 4.0f));
                continue;
            }

            UIBezierPath *line = [UIBezierPath bezierPath];
            UIBezierPath *area = s.fillArea ? [UIBezierPath bezierPath] : nil;
            CGFloat firstX = 0, lastX = 0;

            for (NSUInteger idx = 0; idx < seg.count; idx++) {
                KMChartSeriesPoint *pt = seg[idx];
                CGFloat px = plot.origin.x + (CGFloat)((pt.time - minT) / spanT) * plot.size.width;
                double clampedV = MAX(minY, MIN(maxY, pt.value));
                CGFloat py = CGRectGetMaxY(plot) - (CGFloat)((clampedV - minY) / spanY) * plot.size.height;
                if (idx == 0) {
                    firstX = px;
                    [line moveToPoint:CGPointMake(px, py)];
                    if (area) {
                        [area moveToPoint:CGPointMake(px, CGRectGetMaxY(plot))];
                        [area addLineToPoint:CGPointMake(px, py)];
                    }
                } else {
                    [line addLineToPoint:CGPointMake(px, py)];
                    if (area) [area addLineToPoint:CGPointMake(px, py)];
                }
                lastX = px;
            }

            if (area) {
                [area addLineToPoint:CGPointMake(lastX, CGRectGetMaxY(plot))];
                [area addLineToPoint:CGPointMake(firstX, CGRectGetMaxY(plot))];
                [area closePath];
                CGContextSaveGState(ctx);
                [area addClip];
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                NSArray *gcols = @[
                    (id)[s.color colorWithAlphaComponent:0.32f].CGColor,
                    (id)[s.color colorWithAlphaComponent:0.03f].CGColor
                ];
                CGGradientRef gr = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)gcols, NULL);
                CGContextDrawLinearGradient(ctx, gr, CGPointMake(0, plot.origin.y), CGPointMake(0, CGRectGetMaxY(plot)), 0);
                CGGradientRelease(gr);
                CGColorSpaceRelease(cs);
                CGContextRestoreGState(ctx);
            }

            [s.color setStroke];
            line.lineWidth = 1.6f;
            line.lineJoinStyle = kCGLineJoinRound;
            [line stroke];

            // Mark clamped points with amber micro dot
            for (KMChartSeriesPoint *pt in seg) {
                if (pt.clamped) {
                    CGFloat px = plot.origin.x + (CGFloat)((pt.time - minT) / spanT) * plot.size.width;
                    double clampedV = MAX(minY, MIN(maxY, pt.value));
                    CGFloat py = CGRectGetMaxY(plot) - (CGFloat)((clampedV - minY) / spanY) * plot.size.height;
                    [[UIColor colorWithRed:1.0f green:0.75f blue:0.20f alpha:1.0f] setFill];
                    CGContextFillEllipseInRect(ctx, CGRectMake(px - 2.0f, py - 2.0f, 4.0f, 4.0f));
                }
            }
        }
    }

    if (!hasAnyValid) {
        [[UIColor colorWithWhite:0.65f alpha:0.8f] setFill];
        [@"暂无采样数据" drawInRect:CGRectMake(cavity.origin.x, CGRectGetMidY(cavity) - 9.0f, cavity.size.width, 18.0f)
                           withFont:[KMTheme regularFont:12.0f]
                      lineBreakMode:NSLineBreakByTruncatingTail
                          alignment:NSTextAlignmentCenter];
    }

    // Touch Crosshair & Tooltip
    if (self.trackingTouch && hasAnyValid) {
        CGFloat cx = MAX(plot.origin.x, MIN(CGRectGetMaxX(plot), self.touchX));
        NSTimeInterval cursorT = minT + (NSTimeInterval)((cx - plot.origin.x) / MAX(1.0f, plot.size.width)) * spanT;

        [[UIColor colorWithWhite:1.0f alpha:0.55f] setStroke];
        CGContextSetLineWidth(ctx, 1.0f);
        CGContextMoveToPoint(ctx, cx, cavity.origin.y + 4.0f);
        CGContextAddLineToPoint(ctx, cx, CGRectGetMaxY(cavity) - 4.0f);
        CGContextStrokePath(ctx);

        NSMutableArray *tipEntries = [NSMutableArray array];
        [tipEntries addObject:@{@"text": KMFormatLocalTime(cursorT, @"MM-dd HH:mm:ss"),
                                @"color": [UIColor colorWithWhite:0.78f alpha:1.0f]}];

        for (KMChartSeries *s in self.seriesList) {
            KMChartSeriesPoint *nearest = nil;
            NSTimeInterval bestDist = INFINITY;
            for (KMChartSeriesPoint *p in s.points) {
                NSTimeInterval d = fabs(p.time - cursorT);
                if (d < bestDist) {
                    bestDist = d;
                    nearest = p;
                }
            }
            if (nearest && nearest.valid) {
                CGFloat px = plot.origin.x + (CGFloat)((nearest.time - minT) / spanT) * plot.size.width;
                double clampedV = MAX(minY, MIN(maxY, nearest.value));
                CGFloat py = CGRectGetMaxY(plot) - (CGFloat)((clampedV - minY) / spanY) * plot.size.height;
                [s.color setFill];
                CGContextFillEllipseInRect(ctx, CGRectMake(px - 3.5f, py - 3.5f, 7.0f, 7.0f));
                [[UIColor whiteColor] setStroke];
                CGContextStrokeEllipseInRect(ctx, CGRectMake(px - 3.5f, py - 3.5f, 7.0f, 7.0f));

                NSString *vStr = self.valueFormatter ? self.valueFormatter(nearest.value) : [NSString stringWithFormat:@"%.1f", nearest.value];
                if (nearest.clamped) {
                    NSString *rawStr = self.valueFormatter ? self.valueFormatter(nearest.rawValue) : [NSString stringWithFormat:@"%.0f", nearest.rawValue];
                    vStr = [NSString stringWithFormat:@"%@ (原%@)", vStr, rawStr];
                }
                [tipEntries addObject:@{@"text": [NSString stringWithFormat:@"%@: %@", s.name, vStr],
                                        @"color": s.color ?: [UIColor whiteColor]}];
            } else if (nearest && !nearest.valid) {
                [tipEntries addObject:@{@"text": [NSString stringWithFormat:@"%@: 丢包/无数据", s.name],
                                        @"color": [UIColor colorWithRed:1.0f green:0.42f blue:0.48f alpha:1.0f]}];
            }
        }

        CGFloat boxW = 152.0f;
        CGFloat boxH = 8.0f + tipEntries.count * 13.0f;
        CGFloat bx = (cx + boxW + 10.0f <= CGRectGetMaxX(cavity)) ? (cx + 8.0f) : (cx - boxW - 8.0f);
        bx = MAX(cavity.origin.x + 6.0f, bx);
        CGRect tipRect = CGRectMake(bx, cavity.origin.y + 6.0f, boxW, boxH);
        [[UIColor colorWithWhite:0.04f alpha:0.88f] setFill];
        UIBezierPath *tp = [UIBezierPath bezierPathWithRoundedRect:tipRect cornerRadius:5.0f];
        [tp fill];
        [[UIColor colorWithWhite:1.0f alpha:0.25f] setStroke];
        tp.lineWidth = 0.8f;
        [tp stroke];

        for (NSUInteger i = 0; i < tipEntries.count; i++) {
            NSDictionary *entry = tipEntries[i];
            [(UIColor *)entry[@"color"] setFill];
            [(NSString *)entry[@"text"] drawInRect:CGRectMake(tipRect.origin.x + 6.0f, tipRect.origin.y + 4.0f + i * 13.0f, boxW - 12.0f, 13.0f)
                                          withFont:[KMTheme monoFont:9.5f]
                                     lineBreakMode:NSLineBreakByTruncatingTail];
        }
    }
    CGContextRestoreGState(ctx);

    // X axis time ticks below cavity
    CGFloat ty = CGRectGetMaxY(cavity) + 4.0f;
    [theme.textMuted setFill];
    NSTimeInterval midT = (minT + maxT) * 0.5;
    NSString *fmt = (spanT > 24 * 3600) ? @"MM-dd HH:mm" : @"HH:mm";
    [KMFormatLocalTime(minT, fmt) drawInRect:CGRectMake(pad + 4.0f, ty, 84.0f, 13.0f)
                                    withFont:[KMTheme monoFont:9.5f]
                               lineBreakMode:NSLineBreakByTruncatingTail];
    [KMFormatLocalTime(midT, fmt) drawInRect:CGRectMake((self.bounds.size.width - 84.0f) * 0.5f, ty, 84.0f, 13.0f)
                                    withFont:[KMTheme monoFont:9.5f]
                               lineBreakMode:NSLineBreakByTruncatingTail
                                   alignment:NSTextAlignmentCenter];
    [KMFormatLocalTime(maxT, fmt) drawInRect:CGRectMake(self.bounds.size.width - pad - 88.0f, ty, 84.0f, 13.0f)
                                    withFont:[KMTheme monoFont:9.5f]
                               lineBreakMode:NSLineBreakByTruncatingTail
                                   alignment:NSTextAlignmentRight];
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    UITouch *t = [touches anyObject];
    if (t) {
        self.trackingTouch = YES;
        self.touchX = [t locationInView:self].x;
        [self setNeedsDisplay];
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    UITouch *t = [touches anyObject];
    if (t) {
        self.trackingTouch = YES;
        self.touchX = [t locationInView:self].x;
        [self setNeedsDisplay];
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    self.trackingTouch = NO;
    [self setNeedsDisplay];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    self.trackingTouch = NO;
    [self setNeedsDisplay];
}

@end
