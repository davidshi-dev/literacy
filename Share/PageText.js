// Safari's share sheet runs this on the page and hands the result to the extension, so a web page is read
// from its text and the link is never loaded (002-viewing-capture FR-018).
var ExtensionPreprocessingJS = {
    run: function(arguments) {
        arguments.completionFunction({ "url": document.URL, "text": document.body ? document.body.innerText : "" });
    }
};
