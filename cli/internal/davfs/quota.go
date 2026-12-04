package davfs

import (
	"context"
	"encoding/xml"
	"net/http"
	"strconv"
	"sync"
	"time"

	"golang.org/x/net/webdav"

	"github.com/neelsatyavolu/infocus-drive/cli/internal/api"
)

const (
	quotaTTL     = time.Minute     // macOS asks for the volume's size every few seconds
	quotaTimeout = 5 * time.Second // a slow answer must not hold up Finder
)

var (
	quotaAvailable = xml.Name{Space: "DAV:", Local: "quota-available-bytes"}
	quotaUsed      = xml.Name{Space: "DAV:", Local: "quota-used-bytes"}
)

type cachedQuota struct {
	mu    sync.Mutex
	usage api.Usage
	at    time.Time
	ok    bool
}

// topDir is the mount's top folder. It also answers the RFC 4331 quota
// properties, which macOS's WebDAV client reads for the volume's size and
// free space; without them the volume shows no capacity.
type topDir struct{ dirFile }

func (d *topDir) DeadProps() (map[xml.Name]webdav.Property, error) {
	u, ok := d.fs.capacity(d.ctx)
	if !ok {
		return nil, nil // unknown: the properties are simply missing (404)
	}
	return map[xml.Name]webdav.Property{
		quotaAvailable: {XMLName: quotaAvailable, InnerXML: []byte(strconv.FormatInt(max(u.Free, 0), 10))},
		quotaUsed:      {XMLName: quotaUsed, InnerXML: []byte(strconv.FormatInt(max(u.Used, 0), 10))},
	}, nil
}

// Patch refuses every change, as for any file without dead properties.
func (d *topDir) Patch(patches []webdav.Proppatch) ([]webdav.Propstat, error) {
	pstat := webdav.Propstat{Status: http.StatusForbidden}
	for _, patch := range patches {
		for _, p := range patch.Props {
			pstat.Props = append(pstat.Props, webdav.Property{XMLName: p.XMLName})
		}
	}
	return []webdav.Propstat{pstat}, nil
}

// capacity is the default share's storage use, asked for at most once per
// quotaTTL. On an error it keeps the last answer it had.
func (f *FS) capacity(ctx context.Context) (api.Usage, bool) {
	q := &f.quota
	q.mu.Lock()
	defer q.mu.Unlock()
	if !q.at.IsZero() && time.Since(q.at) < quotaTTL {
		return q.usage, q.ok
	}
	ctx, cancel := context.WithTimeout(ctx, quotaTimeout)
	defer cancel()
	u, err := f.client.Usage(ctx)
	q.at = time.Now() // a failure also waits quotaTTL before asking again
	if err != nil || u.Total <= 0 {
		return q.usage, q.ok
	}
	q.usage, q.ok = u, true
	return u, true
}

// The speed-test layer wraps the top folder (speedtest.go rootDir); pass the
// quota properties through it.
func (r *rootDir) DeadProps() (map[xml.Name]webdav.Property, error) {
	if dph, ok := r.File.(webdav.DeadPropsHolder); ok {
		return dph.DeadProps()
	}
	return nil, nil
}

func (r *rootDir) Patch(patches []webdav.Proppatch) ([]webdav.Propstat, error) {
	if dph, ok := r.File.(webdav.DeadPropsHolder); ok {
		return dph.Patch(patches)
	}
	return (&topDir{}).Patch(patches)
}
