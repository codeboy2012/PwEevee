#import <Security/Security.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "LyricsTranslation.h"
#import "CloudTranslation.h"

// The cloud models, in the order the Lyrics page lists them. All but Gemini, Claude and Gemini's own API
// speak OpenAI's chat completions, so one request and one answer reader serve them; `server` names the
// ones whose address the user sets (a model on their own machine, or any other endpoint).
typedef NS_ENUM(NSInteger, SGCloudStyle) { SGCloudOpenAI, SGCloudAnthropic, SGCloudGoogle };

static NSDictionary *geminiProvider(void) {
    return @{@"name": @"Gemini", @"slug": @"gemini", @"style": @(SGCloudGoogle), @"service": @"PwEevee.Gemini",
             @"legacy": @"Taurus.Gemini", @"model": @"gemini-flash-latest",
             @"url": @"https://generativelanguage.googleapis.com/v1beta/models/%@:generateContent"};
}

static NSArray<NSDictionary *> *providers(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[
            geminiProvider(),
            @{@"name": @"OpenAI", @"slug": @"openai", @"style": @(SGCloudOpenAI), @"model": @"gpt-4o-mini",
              @"url": @"https://api.openai.com/v1/chat/completions"},
            @{@"name": @"Claude", @"slug": @"anthropic", @"style": @(SGCloudAnthropic), @"model": @"claude-sonnet-4-5",
              @"url": @"https://api.anthropic.com/v1/messages", @"version": @"2023-06-01"},
            @{@"name": @"Groq", @"slug": @"groq", @"style": @(SGCloudOpenAI), @"model": @"llama-3.3-70b-versatile",
              @"url": @"https://api.groq.com/openai/v1/chat/completions"},
            @{@"name": @"Mistral", @"slug": @"mistral", @"style": @(SGCloudOpenAI), @"model": @"mistral-small-latest",
              @"url": @"https://api.mistral.ai/v1/chat/completions"},
            @{@"name": @"DeepSeek", @"slug": @"deepseek", @"style": @(SGCloudOpenAI), @"model": @"deepseek-chat",
              @"url": @"https://api.deepseek.com/chat/completions"},
            @{@"name": @"OpenRouter", @"slug": @"openrouter", @"style": @(SGCloudOpenAI), @"model": @"openai/gpt-4o-mini",
              @"url": @"https://openrouter.ai/api/v1/chat/completions"},
            @{@"name": @"xAI", @"slug": @"xai", @"style": @(SGCloudOpenAI), @"model": @"grok-4",
              @"url": @"https://api.x.ai/v1/chat/completions"},
            @{@"name": @"Together", @"slug": @"together", @"style": @(SGCloudOpenAI),
              @"model": @"meta-llama/Llama-3.3-70B-Instruct-Turbo", @"url": @"https://api.together.xyz/v1/chat/completions"},
            @{@"name": @"Perplexity", @"slug": @"perplexity", @"style": @(SGCloudOpenAI), @"model": @"sonar",
              @"url": @"https://api.perplexity.ai/chat/completions"},
            @{@"name": @"Ollama", @"slug": @"ollama", @"style": @(SGCloudOpenAI), @"model": @"llama3.2",
              @"url": @"http://127.0.0.1:11434/v1/chat/completions", @"server": @YES, @"keyless": @YES},
            @{@"name": @"Custom", @"slug": @"custom", @"style": @(SGCloudOpenAI), @"model": @"",
              @"url": @"", @"server": @YES, @"keyless": @YES},
        ];
    });
    return list;
}

static NSDictionary *provider(void) {
    NSArray<NSDictionary *> *all = providers();
    NSInteger index = SGCloudProviderIndex();
    return index >= 0 && index < (NSInteger)all.count ? all[(NSUInteger)index] : all.firstObject;
}

#pragma mark - the settings

NSInteger SGCloudProviderIndex(void) {
    NSInteger index = SGInt(SGKeyLyricsCloudProvider, 0);
    return index >= 0 && index < (NSInteger)providers().count ? index : 0;
}

NSInteger SGTranslatorChoice(void) {
    NSInteger choice = SGInt(SGKeyLyricsTranslator, 0);
    return choice >= 0 && choice <= 2 ? choice : 0;
}

NSString *SGTranslatorChoiceName(void) {
    return @[@"On device", @"Public translator", @"Cloud model"][(NSUInteger)SGTranslatorChoice()];
}

NSArray<NSString *> *SGCloudProviderNames(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSDictionary *entry in providers()) [names addObject:entry[@"name"]];
    return names;
}

NSString *SGCloudProviderName(void) { return provider()[@"name"]; }
BOOL SGCloudProviderNeedsKey(void) { return ![provider()[@"keyless"] boolValue]; }

static NSString *modelKey(void) { return [NSString stringWithFormat:@"spotifyglass.lyrics.cloud.%@.model", provider()[@"slug"]]; }
static NSString *serverKey(void) { return [NSString stringWithFormat:@"spotifyglass.lyrics.cloud.%@.server", provider()[@"slug"]]; }

NSString *SGCloudModel(void) {
    NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:modelKey()];
    return stored.length ? stored : provider()[@"model"];
}

NSString *SGCloudServer(void) {
    return [NSUserDefaults.standardUserDefaults stringForKey:serverKey()] ?: @"";
}

#pragma mark - the key

static NSString *keyService(NSDictionary *entry) {
    return entry[@"service"] ?: [NSString stringWithFormat:@"PwEevee.Cloud.%@", entry[@"slug"]];
}

static NSDictionary *keyQuery(NSString *service) {
    return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService: service, (__bridge id)kSecAttrAccount: @"api-key"};
}

static NSString *keyInService(NSString *service) {
    NSMutableDictionary *query = [keyQuery(service) mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef data = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &data) != errSecSuccess || !data) return nil;
    NSString *key = [[NSString alloc] initWithData:(__bridge_transfer NSData *)data encoding:NSUTF8StringEncoding];
    return key.length ? key : nil;
}

static void storeKey(NSString *service, NSString *key) {
    SecItemDelete((__bridge CFDictionaryRef)keyQuery(service));
    if (!key.length) return;
    NSMutableDictionary *item = [keyQuery(service) mutableCopy];
    item[(__bridge id)kSecValueData] = [key dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
    if (status != errSecSuccess) SGLog(@"translate: the key could not be kept (%d)", (int)status);
}

static NSString *storedKey(void) {
    NSDictionary *entry = provider();
    NSString *service = keyService(entry);
    NSString *key = keyInService(service);
    if (key) return key;
    // A key kept by a build from before the rename lives under the old service name.
    NSString *legacy = entry[@"legacy"];
    if (!legacy) return nil;
    key = keyInService(legacy);
    if (!key) return nil;
    storeKey(service, key);
    SecItemDelete((__bridge CFDictionaryRef)keyQuery(legacy));
    return key;
}

BOOL SGCloudHasKey(void) {
    return storedKey() != nil;
}

#pragma mark - asking a cloud model

static NSString *spokenLanguage(NSString *tag) {
    return [[NSLocale localeWithLocaleIdentifier:@"en"] localizedStringForLocaleIdentifier:tag] ?: tag;
}

// The instruction every model gets: the song as a JSON array, the answer as a JSON array of the same length.
static NSString *promptFor(NSArray<NSString *> *texts, NSString *languageTag) {
    NSString *language = spokenLanguage(languageTag);
    NSData *input = [NSJSONSerialization dataWithJSONObject:texts options:0 error:nil];
    return [NSString stringWithFormat:
        @"Translate the lines of this song into %@. Answer with a JSON array of exactly %lu strings, one "
        @"per input line and in the same order, and nothing else. Translate the meaning naturally, keep each "
        @"line short like a lyric, and keep an empty line empty. A line already in %@ stays as it is.\n\n%@",
        language, (unsigned long)texts.count, language, [[NSString alloc] initWithData:input encoding:NSUTF8StringEncoding]];
}

static NSMutableURLRequest *requestFor(NSDictionary *entry, NSArray<NSString *> *texts, NSString *languageTag,
                                       NSString *key) {
    NSString *server = SGCloudServer();
    NSString *url = server.length ? server : entry[@"url"];
    NSString *model = SGCloudModel();
    if ([entry[@"style"] integerValue] == SGCloudGoogle) url = [NSString stringWithFormat:url, model];
    if (!url.length) return nil;
    NSString *prompt = promptFor(texts, languageTag);
    NSDictionary *body;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 60;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    switch ([entry[@"style"] integerValue]) {
        case SGCloudGoogle: {
            // Lyrics are often explicit, and translating them is what the user asked for, so every filter
            // that can be lowered is. Recitation cannot be switched off, and is named when it stops an answer.
            NSMutableArray *safety = [NSMutableArray array];
            for (NSString *category in @[@"HARM_CATEGORY_HARASSMENT", @"HARM_CATEGORY_HATE_SPEECH",
                                         @"HARM_CATEGORY_SEXUALLY_EXPLICIT", @"HARM_CATEGORY_DANGEROUS_CONTENT"]) {
                [safety addObject:@{@"category": category, @"threshold": @"BLOCK_NONE"}];
            }
            body = @{
                @"contents": @[@{@"parts": @[@{@"text": prompt}]}],
                @"safetySettings": safety,
                @"generationConfig": @{
                    @"responseMimeType": @"application/json",
                    @"responseSchema": @{@"type": @"ARRAY", @"items": @{@"type": @"STRING"}},
                    @"thinkingConfig": @{@"thinkingLevel": @"low"},
                },
            };
            [request setValue:key forHTTPHeaderField:@"x-goog-api-key"];
            break;
        }
        case SGCloudAnthropic: {
            body = @{@"model": model, @"max_tokens": @4096,
                     @"messages": @[@{@"role": @"user", @"content": prompt}]};
            [request setValue:key forHTTPHeaderField:@"x-api-key"];
            [request setValue:entry[@"version"] ?: @"2023-06-01" forHTTPHeaderField:@"anthropic-version"];
            break;
        }
        default: {
            body = @{@"model": model, @"temperature": @0.2,
                     @"messages": @[@{@"role": @"system", @"content": @"You translate song lyrics. Answer with JSON only."},
                                    @{@"role": @"user", @"content": prompt}]};
            if (key.length) [request setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
            break;
        }
    }
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    return request;
}

// The answer's JSON array, whether the model wrapped it in a code fence or in prose, or nil.
static NSArray<NSString *> *linesInText(NSString *text, NSUInteger count) {
    if (![text isKindOfClass:NSString.class] || !text.length) return nil;
    NSRange first = [text rangeOfString:@"["], last = [text rangeOfString:@"]" options:NSBackwardsSearch];
    if (first.location == NSNotFound || last.location == NSNotFound || last.location < first.location) return nil;
    NSString *json = [text substringWithRange:NSMakeRange(first.location, last.location - first.location + 1)];
    id parsed = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (![parsed isKindOfClass:NSArray.class] || [parsed count] != count) return nil;
    NSMutableArray<NSString *> *clean = [NSMutableArray arrayWithCapacity:count];
    for (id line in parsed) [clean addObject:[line isKindOfClass:NSString.class] ? line : @""];
    return clean;
}

static NSString *textInReply(id root, NSInteger style) {
    if (![root isKindOfClass:NSDictionary.class]) return nil;
    if (style == SGCloudGoogle) {
        id candidates = root[@"candidates"], first = [candidates isKindOfClass:NSArray.class] ? [candidates firstObject] : nil;
        id content = [first isKindOfClass:NSDictionary.class] ? first[@"content"] : nil;
        id parts = [content isKindOfClass:NSDictionary.class] ? content[@"parts"] : nil;
        id text = [parts isKindOfClass:NSArray.class] && [[parts firstObject] isKindOfClass:NSDictionary.class] ? [parts firstObject][@"text"] : nil;
        return [text isKindOfClass:NSString.class] ? text : nil;
    }
    if (style == SGCloudAnthropic) {
        id content = root[@"content"];
        id first = [content isKindOfClass:NSArray.class] ? [content firstObject] : nil;
        id text = [first isKindOfClass:NSDictionary.class] ? first[@"text"] : nil;
        return [text isKindOfClass:NSString.class] ? text : nil;
    }
    id choices = root[@"choices"], first = [choices isKindOfClass:NSArray.class] ? [choices firstObject] : nil;
    id message = [first isKindOfClass:NSDictionary.class] ? first[@"message"] : nil;
    id content = [message isKindOfClass:NSDictionary.class] ? message[@"content"] : nil;
    return [content isKindOfClass:NSString.class] ? content : nil;
}

// Google's advice for a busy model or a full minute's quota (408, 429, 5xx): ask again after about 1, 2 and
// 4 s, spread a little so phones do not all come back at once. A key turned down is not asked again.
static void send(NSMutableURLRequest *request, NSUInteger attempt, void (^finished)(NSData *data, NSInteger status, NSError *error)) {
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (attempt < 3 && !error && (status == 408 || status == 429 || status >= 500)) {
            double delay = (double)(1 << attempt) * (0.75 + arc4random_uniform(500) / 1000.0);
            SGLog(@"translate: %ld, asking again in %.1f s", (long)status, delay);
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                send(request, attempt + 1, finished);
            });
            return;
        }
        finished(data, status, error);
    }] resume];
}

static NSString *problemFor(NSString *service, NSInteger status, id root, NSError *error) {
    if (error) return [NSString stringWithFormat:@"%@ could not be reached.", service];
    NSString *said = [root isKindOfClass:NSDictionary.class] && [root[@"error"] isKindOfClass:NSDictionary.class]
                   ? root[@"error"][@"message"] : nil;
    if (status == 401 || status == 403) return [NSString stringWithFormat:@"%@ turned the key down. Check it on the Lyrics page.", service];
    if (status == 404) return [NSString stringWithFormat:@"%@ does not know that model. Check the model on the Lyrics page.", service];
    if (status == 429) return [NSString stringWithFormat:@"%@'s limit is reached for now.", service];
    if (status == 503 || status == 500) return [NSString stringWithFormat:@"%@ is busy right now. Try again in a minute.", service];
    if (status != 200) {
        return [said isKindOfClass:NSString.class] && said.length
             ? [NSString stringWithFormat:@"%@ did not translate the song: %@", service, said]
             : [NSString stringWithFormat:@"%@ did not translate the song (%ld).", service, (long)status];
    }
    return [NSString stringWithFormat:@"%@'s answer could not be read. Try again.", service];
}

static NSMutableDictionary<NSString *, NSArray<NSString *> *> *sg_cloudDone;   // per launch

void SGLyricsTranslateWithCloud(NSString *trackID, NSArray<SGKaraokeLine *> *lines, NSString *languageTag,
                                void (^done)(NSArray<NSString *> *translations, NSString *error)) {
    NSDictionary *entry = provider();
    NSString *service = entry[@"name"];
    NSString *key = storedKey();
    if (SGCloudProviderNeedsKey() && !key.length) {
        done(nil, [NSString stringWithFormat:@"Add a %@ API key on the Lyrics page first.", service]);
        return;
    }
    if (!sg_cloudDone) sg_cloudDone = [NSMutableDictionary dictionary];
    NSString *memo = [NSString stringWithFormat:@"%@|%@|%@", entry[@"slug"], trackID, languageTag];
    if (trackID && sg_cloudDone[memo].count == lines.count) {
        done(sg_cloudDone[memo], nil);
        return;
    }
    NSMutableArray<NSString *> *texts = [NSMutableArray arrayWithCapacity:lines.count];
    for (SGKaraokeLine *line in lines) [texts addObject:SGKaraokeLineText(line) ?: @""];
    NSMutableURLRequest *request = requestFor(entry, texts, languageTag, key);
    if (!request) {
        done(nil, @"Set the server this model answers on the Lyrics page first.");
        return;
    }
    send(request, 0, ^(NSData *data, NSInteger status, NSError *error) {
        id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *text = textInReply(root, [entry[@"style"] integerValue]);
        NSArray<NSString *> *translations = linesInText(text, texts.count);
        NSString *problem = translations ? nil : problemFor(service, status, root, error);
        SGLog(@"translate: %@ via %@, %@ lines: %@", @(texts.count), entry[@"slug"], languageTag,
              translations ? @"translated" : problem);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (translations && trackID) sg_cloudDone[memo] = translations;
            done(translations, problem);
        });
    });
}

#pragma mark - the public translator

// Google's translate endpoint, the keyless one the web page itself uses. Long songs go a few lines at a
// time so one answer stays short and its lines stay in order.
static NSString *const kPublicURL = @"https://translate.googleapis.com/translate_a/single";
static const NSUInteger kPublicChunk = 12;
static NSMutableDictionary<NSString *, NSArray<NSString *> *> *sg_publicDone;

static NSString *publicTag(NSString *tag) {
    NSString *lower = tag.lowercaseString;
    if ([lower hasPrefix:@"zh-hant"] || [lower hasPrefix:@"zh-tw"] || [lower hasPrefix:@"zh-hk"]) return @"zh-TW";
    if ([lower hasPrefix:@"zh"]) return @"zh-CN";
    return [[tag componentsSeparatedByString:@"-"] firstObject] ?: tag;
}

static NSURL *publicRequestURL(NSString *text, NSString *tag) {
    NSURLComponents *parts = [NSURLComponents componentsWithString:kPublicURL];
    parts.queryItems = @[[NSURLQueryItem queryItemWithName:@"client" value:@"gtx"],
                         [NSURLQueryItem queryItemWithName:@"sl" value:@"auto"],
                         [NSURLQueryItem queryItemWithName:@"tl" value:publicTag(tag)],
                         [NSURLQueryItem queryItemWithName:@"dt" value:@"t"],
                         [NSURLQueryItem queryItemWithName:@"q" value:text]];
    return parts.URL;
}

// The translated text of one request: its segments, in order.
static NSString *publicTextIn(id root) {
    if (![root isKindOfClass:NSArray.class] || ![[(NSArray *)root firstObject] isKindOfClass:NSArray.class]) return nil;
    NSMutableString *text = [NSMutableString string];
    for (id segment in [(NSArray *)root firstObject]) {
        if ([segment isKindOfClass:NSArray.class] && [[(NSArray *)segment firstObject] isKindOfClass:NSString.class])
            [text appendString:[(NSArray *)segment firstObject]];
    }
    return text.length ? text : nil;
}

static void publicTranslateChunk(NSArray<NSString *> *chunk, NSString *languageTag,
                                 void (^done)(NSArray<NSString *> *lines, NSString *error)) {
    NSURL *url = publicRequestURL([chunk componentsJoinedByString:@"\n"], languageTag);
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.timeoutInterval = 30;
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *text = publicTextIn(root);
        NSArray<NSString *> *split = text ? [text componentsSeparatedByString:@"\n"] : nil;
        if ([split count] != [chunk count]) {
            // The lines came back run together (or apart): ask for them one at a time instead.
            NSMutableArray<NSString *> *oneByOne = [NSMutableArray arrayWithCapacity:chunk.count];
            for (NSString *line in chunk) {
                if (!line.length) { [oneByOne addObject:@""]; continue; }
                NSData *body = [NSData dataWithContentsOfURL:publicRequestURL(line, languageTag)];
                NSString *alone = body ? publicTextIn([NSJSONSerialization JSONObjectWithData:body options:0 error:nil]) : nil;
                if (!alone.length) {
                    done(nil, status == 429 ? @"The public translator is rate limiting this iPhone. Try again later."
                                            : @"The public translator could not translate the song.");
                    return;
                }
                [oneByOne addObject:[alone stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
            }
            done(oneByOne, nil);
            return;
        }
        done(split, nil);
    }] resume];
}

void SGLyricsTranslateWithPublic(NSString *trackID, NSArray<SGKaraokeLine *> *lines, NSString *languageTag,
                                 void (^done)(NSArray<NSString *> *translations, NSString *error)) {
    if (!sg_publicDone) sg_publicDone = [NSMutableDictionary dictionary];
    NSString *memo = [NSString stringWithFormat:@"public|%@|%@", trackID, languageTag];
    if (trackID && sg_publicDone[memo].count == lines.count) {
        done(sg_publicDone[memo], nil);
        return;
    }
    NSMutableArray<NSString *> *texts = [NSMutableArray arrayWithCapacity:lines.count];
    for (SGKaraokeLine *line in lines) [texts addObject:SGKaraokeLineText(line) ?: @""];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:texts.count];
    __block __weak void (^weakStep)(NSUInteger);
    void (^step)(NSUInteger) = ^(NSUInteger start) {
        NSUInteger end = MIN(start + kPublicChunk, texts.count);
        NSArray<NSString *> *chunk = [texts subarrayWithRange:NSMakeRange(start, end - start)];
        publicTranslateChunk(chunk, languageTag, ^(NSArray<NSString *> *translated, NSString *error) {
            if (!translated) {
                dispatch_async(dispatch_get_main_queue(), ^{ done(nil, error); });
                return;
            }
            [out addObjectsFromArray:translated];
            if (end < texts.count) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                    weakStep(end);
                });
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (trackID) sg_publicDone[memo] = out;
                done(out, nil);
            });
        });
    };
    weakStep = step;
    step(0);
}

#pragma mark - the rows

static void choiceChanged(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGLyricsTranslationsDidChangeNotification object:nil];
}

// A line of text in an alert: the key, the model, the server.
static void askForText(NSString *title, NSString *message, NSString *placeholder, BOOL secure, NSString *current,
                       NSString *removeTitle, void (^save)(NSString *text), void (^remove)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    __weak UIAlertController *weakAlert = alert;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = placeholder;
        field.text = current;
        field.secureTextEntry = secure;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = secure ? UITextAutocapitalizationTypeNone : UITextAutocapitalizationTypeNone;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSMutableCharacterSet *around = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet];
        [around addCharactersInString:@"\"'“”‘’"];
        NSString *text = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:around];
        if (save) save(text);
        choiceChanged();
    }]];
    if (remove) {
        [alert addAction:[UIAlertAction actionWithTitle:removeTitle ?: @"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            remove();
            choiceChanged();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void askForKey(void) {
    NSDictionary *entry = provider();
    NSString *name = entry[@"name"];
    void (^remove)(void) = nil;
    if (SGCloudHasKey()) remove = ^{ storeKey(keyService(entry), nil); };
    askForText([NSString stringWithFormat:@"%@ API key", name],
               [NSString stringWithFormat:@"Translate with %@ sends the song's lyrics to %@, on your own key. The key stays in this iPhone's Keychain.", name, name],
               @"API key", YES, nil, @"Remove",
               ^(NSString *text) { if (text.length) storeKey(keyService(entry), text); }, remove);
}

SGModRow *SGTranslatorRow(void) {
    SGModRow *row = SGChoiceRow(@"Translator", @"On this iPhone unless you pick another",
                                SGKeyLyricsTranslator, @[@"On device", @"Public translator", @"Cloud model"], 0);
    row.choiceNotes = @[@"Apple's Translate, and Apple Intelligence where it is on. Nothing leaves the iPhone.",
                        @"Google's public translator on the web. No key to add, but the lyrics go out to it.",
                        @"A model on your own key: Gemini, OpenAI, Claude, Groq, Mistral, DeepSeek, OpenRouter and more."];
    row.choiceFooter = @"The lyrics' corner menu offers every translator that is ready, this one first.";
    row.chosen = ^(NSInteger index) { choiceChanged(); };
    return row;
}

SGModRow *SGCloudProviderRow(void) {
    SGModRow *row = SGChoiceRow(@"Cloud model", @"Which AI translates the song", SGKeyLyricsCloudProvider,
                                SGCloudProviderNames(), 0);
    row.choiceFooter = @"Each has its own key and model, kept on this iPhone. Ollama and Custom answer on a server you name.";
    row.visible = ^BOOL { return SGTranslatorChoice() == 2; };
    row.chosen = ^(NSInteger index) { choiceChanged(); };
    return row;
}

SGModRow *SGCloudKeyRow(void) {
    SGModRow *row = SGStatActionRow(@"API key", @"Kept in the Keychain, never in settings exports",
                                    ^NSString *{
        if (SGCloudHasKey()) return @"Set";
        return SGCloudProviderNeedsKey() ? @"Off" : @"Not needed";
    }, ^{ askForKey(); });
    row.visible = ^BOOL { return SGTranslatorChoice() == 2; };
    return row;
}

SGModRow *SGCloudModelRow(void) {
    SGModRow *row = SGStatActionRow(@"Model", @"The name the provider knows it by", ^NSString *{ return SGCloudModel(); },
                ^{
            askForText(@"Model", [NSString stringWithFormat:@"The model %@ receives translations with.", SGCloudProviderName()],
                       SGCloudProviderName(), NO, SGCloudModel(), @"Default",
                       ^(NSString *text) {
                NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
                if (text.length) [store setObject:text forKey:modelKey()];
                else [store removeObjectForKey:modelKey()];
            }, ^{ [NSUserDefaults.standardUserDefaults removeObjectForKey:modelKey()]; });
        });
    row.visible = ^BOOL { return SGTranslatorChoice() == 2; };
    return row;
}

SGModRow *SGCloudServerRow(void) {
    SGModRow *row = SGStatActionRow(@"Server", @"Where this model answers", ^NSString *{
        return SGCloudServer().length ? SGCloudServer() : @"Default";
    }, ^{
        askForText(@"Server", @"The full address of the model's endpoint, for a server of your own.", @"https://…", NO,
                   SGCloudServer(), @"Default", ^(NSString *text) {
            NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
            if (text.length) [store setObject:text forKey:serverKey()];
            else [store removeObjectForKey:serverKey()];
        }, ^{ [NSUserDefaults.standardUserDefaults removeObjectForKey:serverKey()]; });
    });
    row.visible = ^BOOL { return SGTranslatorChoice() == 2 && [provider()[@"server"] boolValue]; };
    return row;
}

SGModSection *SGLyricsTranslationSection(void) {
    return SGNotedSection(@"Translation",
        @[SGTranslateEverySongRow(), SGTranslatorRow(), SGCloudProviderRow(), SGCloudKeyRow(), SGCloudModelRow(),
          SGCloudServerRow(), SGSavedTranslationsRow()],
        @"On device keeps the lyrics on the iPhone. The public translator and the cloud models send each song's "
        @"lyrics to that service the first time it is translated.");
}
