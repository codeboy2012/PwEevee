// Contributors: the people GitHub lists for the repository, each row opening their page there.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"

static SGModRow *person(NSString *name, NSString *what, NSString *handle) {
    return SGWithSymbol(SGLinkRow(name, what, [@"https://github.com/" stringByAppendingString:handle]), @"person.crop.circle");
}

UIViewController *SGContributorsPage(void) {
    SGModRow *repo = SGWithSymbol(SGLinkRow(@"The repository", @"github.com/codeboy2012/PwEevee", SGRepoURL),
                                  @"chevron.left.forwardslash.chevron.right");
    return [[SGModPage alloc] initWithTitle:@"Contributors"
        intro:@"PwEevee is built by the people who contribute to its repository."
        sections:@[
            SGSection(nil, @[
                person(@"codeboy2012", @"Maintainer · the PwEevee repository", @"codeboy2012"),
                person(@"skopevoj", @"spoti.pw · the foundation PwEevee grew from", @"skopevoj"),
                person(@"BartolomeoRusso9", @"Contributor", @"BartolomeoRusso9"),
                person(@"fatalpsd", @"Contributor", @"fatalpsd"),
            ]),
            SGSection(nil, @[repo]),
        ]
        footer:@"Anyone who opens a pull request is a contributor here. Bug reports, translations and ideas count too."];
}
